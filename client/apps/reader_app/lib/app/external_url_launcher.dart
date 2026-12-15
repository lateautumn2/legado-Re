import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef ExternalUrlLauncher = Future<bool> Function(String url);

const MethodChannel externalLauncherChannel = MethodChannel(
  'io.legado.reader_app/external_launcher',
);

/// Validates that [rawUrl] is an external `http` or `https` URI with a non-empty host.
Uri? parseAllowedExternalHttpUri(String rawUrl) {
  final trimmed = rawUrl.trim();
  if (trimmed.isEmpty) {
    return null;
  }
  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme) {
    return null;
  }
  final scheme = uri.scheme.toLowerCase();
  if ((scheme != 'http' && scheme != 'https') || uri.host.isEmpty) {
    return null;
  }
  return uri;
}

/// Launches [url] in the host operating system's default browser.
/// Only allows `http` and `https` URLs.
Future<bool> launchExternalUrl(
  String url, {
  MethodChannel channel = externalLauncherChannel,
}) async {
  final uri = parseAllowedExternalHttpUri(url);
  if (uri == null) {
    return false;
  }
  final normalized = uri.toString();
  try {
    if (Platform.isAndroid || Platform.isIOS) {
      final launched = await channel.invokeMethod<bool>(
        'openExternalUrl',
        <String, Object?>{'url': normalized},
      );
      return launched ?? false;
    }
    if (Platform.isWindows) {
      final result = await Process.run(
        'rundll32',
        <String>['url.dll,FileProtocolHandler', normalized],
      );
      return result.exitCode == 0;
    }
    if (Platform.isMacOS) {
      final result = await Process.run('open', <String>[normalized]);
      return result.exitCode == 0;
    }
    if (Platform.isLinux) {
      final result = await Process.run('xdg-open', <String>[normalized]);
      return result.exitCode == 0;
    }
  } catch (_) {
    return false;
  }
  return false;
}

final Provider<ExternalUrlLauncher> externalUrlLauncherProvider =
    Provider<ExternalUrlLauncher>((ref) => launchExternalUrl);
