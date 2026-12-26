/**
 * A failed call's HTTP status, or null for an error of our own. The SDK's codes
 * for no answer at all (1) and for an answer it can't read (2) are not
 * statuses: both are a 502.
 */
function statusOf(error) {
  const status = error?.status || error?.statusCode;
  if (!status) return null;
  return status >= 400 && status <= 599 ? status : 502;
}

module.exports = { statusOf };
