// Terraform adds SPA_REPOS, the list of single-page app repos, above this code (see cdn.tf).
function handler(event) {
    const request = event.request;

    // "pr-42-my-site.preview.example.com" -> "pr-42-my-site"
    const name = request.headers.host.value.split('.')[0];

    // A preview can have a secret code after its number: "pr-42--k7x2m9qa4t-my-site".
    // The code becomes part of the folder name, so a wrong one finds no files.
    // Repo names can't start with a dash, so "--" always means a code.
    const match = name.match(/^(?<pr>pr-\d+(?:--[a-z0-9]{10})?)-(?<repo>[^-].*)$/);

    if (!match) {
        return { statusCode: 404, statusDescription: 'Not Found' };
    }

    const isSpa = SPA_REPOS.includes(match.groups.repo);

    // "/.git/HEAD" -> 404, but "/.well-known/..." is public.
    // Check the decoded path so "/%2eenv" cannot get past the hidden file check.
    let path;
    try {
        path = decodeURIComponent(request.uri);
    } catch (e) {
        // Not a valid encoded path, e.g. "/caf%E9". An app can still handle it,
        // because it always gets index.html and S3 never sees the path.
        if (!isSpa) {
            return { statusCode: 404, statusDescription: 'Not Found' };
        }
        path = '/';
    }
    const hasHiddenPart = path.split('/').some((part) => part.startsWith('.') && part !== '.well-known');
    if (hasHiddenPart) {
        return { statusCode: 404, statusDescription: 'Not Found' };
    }

    const isFile = path.split('/').pop().includes('.');

    if (isSpa && !isFile) {
        // "/users/42" is a page inside the app, so load the app itself
        request.uri = '/index.html';
    } else if (request.uri.endsWith('/')) {
        // S3 has no default page for a folder, so ask for index.html
        request.uri += 'index.html';
    } else if (!isFile && !request.uri.startsWith('/.well-known/')) {
        // "/about" -> "/about/", so relative links on the page still work.
        // Files in .well-known often have no dot in their name, so skip those.
        return redirect(`https://${request.headers.host.value}${request.uri}/${queryString(request.querystring)}`);
    }

    // "/style.css" -> "/my-site/pr-42/style.css"
    request.uri = '/' + match.groups.repo + "/" + match.groups.pr + request.uri;
    return request;
}

function redirect(url) {
    // 302, so browsers don't remember it after the preview changes
    return { statusCode: 302, statusDescription: 'Found', headers: { location: { value: url } } };
}

// CloudFront gives the query string as an object, so turn it back into "?a=1&b=2".
// It can't run "for...of", so this uses forEach.
function queryString(params) {
    const pairs = [];
    Object.keys(params).forEach((name) => {
        const values = params[name].multiValue || [params[name]];
        values.forEach((item) => pairs.push(`${name}=${item.value}`));
    });
    return pairs.length ? '?' + pairs.join('&') : '';
}
