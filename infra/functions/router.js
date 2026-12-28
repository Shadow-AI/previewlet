function handler(event) {
    const request = event.request;

    // "pr-42-profile.preview.example.com" -> "pr-42-profile"
    const name = request.headers.host.value.split('.')[0];

    const match = name.match(/^(?<pr>pr-\d+)-(?<repo>.+)$/);

    if (!match) {
        return { statusCode: 404, statusDescription: 'Not Found' };
    }

    // S3 has no default page for a folder, so ask for index.html
    if (request.uri.endsWith('/')) {
        request.uri += 'index.html';
    }

    // "/style.css" -> "/profile/pr-42/style.css"
    request.uri = '/' + match.groups.repo + "/" + match.groups.pr + request.uri;
    return request;
}
