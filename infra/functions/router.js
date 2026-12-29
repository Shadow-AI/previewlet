// Terraform adds SPA_REPOS, the list of single-page app repos, above this code (see cdn.tf).
function handler(event) {
    const request = event.request;

    // "pr-42-profile.preview.example.com" -> "pr-42-profile"
    const name = request.headers.host.value.split('.')[0];

    const match = name.match(/^(?<pr>pr-\d+)-(?<repo>.+)$/);

    if (!match) {
        return { statusCode: 404, statusDescription: 'Not Found' };
    }

    const isSpa = SPA_REPOS.includes(match.groups.repo);
    const isFile = request.uri.split('/').pop().includes('.');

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

    // "/style.css" -> "/profile/pr-42/style.css"
    request.uri = '/' + match.groups.repo + "/" + match.groups.pr + request.uri;
    return request;
}

function redirect(url) {
    // 302, so browsers don't remember it after the preview changes
    return { statusCode: 302, statusDescription: 'Found', headers: { location: { value: url } } };
}

// CloudFront gives the query string as an object, so turn it back into "?a=1&b=2"
function queryString(params) {
    const pairs = [];
    for (const name of Object.keys(params)) {
        const values = params[name].multiValue || [params[name]];
        for (const item of values) {
            pairs.push(`${name}=${item.value}`);
        }
    }
    return pairs.length ? '?' + pairs.join('&') : '';
}
