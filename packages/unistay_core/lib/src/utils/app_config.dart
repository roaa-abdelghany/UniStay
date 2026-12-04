/// Build-time settings, given with `--dart-define`.
///
/// Address of the support mailbox, shown on the help screen.
const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'support@unistay.app');

/// Web address that shared listings link to, without a trailing slash (`SHARE_BASE_URL`). A shared listing links to
/// `<base>/property/<id>`: that page (the `hosting` folder) opens the app on the listing, and anyone who is not
/// signed in is asked to sign in first. The default is the project's Firebase Hosting address; when empty, the share
/// text has no link.
const String shareBaseUrl = String.fromEnvironment('SHARE_BASE_URL', defaultValue: 'https://unistay-196e7.web.app');

/// The key of the assistant's language model (Google Gemini, free tier, from https://aistudio.google.com/apikey), given
/// as `--dart-define=GEMINI_API_KEY=...`. Without it, the assistant falls back to the server's rule-based answers.
const String geminiApiKey = String.fromEnvironment('GEMINI_API_KEY');

/// The Gemini model the assistant uses (`GEMINI_MODEL`).
const String geminiModel = String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-flash-latest');

/// Cloudinary, for photos and videos when Firebase Storage is not set up (it needs the Blaze plan). Both are given as
/// `--dart-define`: the account's cloud name, and the name of an *unsigned* upload preset. When both are set, uploads
/// go there instead of Firebase Storage.
const String cloudinaryCloudName = String.fromEnvironment('CLOUDINARY_CLOUD_NAME');
const String cloudinaryUploadPreset = String.fromEnvironment('CLOUDINARY_UPLOAD_PRESET');
bool get useCloudinary => cloudinaryCloudName.isNotEmpty && cloudinaryUploadPreset.isNotEmpty;
