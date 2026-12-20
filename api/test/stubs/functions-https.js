// Stands in for 'firebase-functions/v2/https' when the parity tests load the Cloud Functions rules, so the
// real Firebase SDK (and its ESM dependencies) is not pulled into this project's tests.
class HttpsError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}
module.exports = { HttpsError };
