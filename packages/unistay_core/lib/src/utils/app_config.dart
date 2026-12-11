/// Build-time settings, given with `--dart-define`.
///
/// Address of the support mailbox, shown on the help screen.
const String supportEmail = String.fromEnvironment('SUPPORT_EMAIL', defaultValue: 'support@unistay.app');

/// Web address of the deployed app without a trailing slash (`SHARE_BASE_URL`). When set, shared
/// listings link to `<base>/#/property/<id>`; when empty, the share text has no link.
const String shareBaseUrl = String.fromEnvironment('SHARE_BASE_URL');
