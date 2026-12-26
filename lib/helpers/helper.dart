import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

class Helper {
  static final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// Resolves a raw company logo path or URL into a full HTTP(S) URL, or
  /// returns `null` when empty/invalid so callers can show the fallback asset.
  static String? resolveCompanyLogoUrl(String? rawLogo) {
    final raw = rawLogo?.trim();
    if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') {
      return null;
    }
    final lower = raw.toLowerCase();
    if (lower.startsWith('http://') || lower.startsWith('https://')) {
      return raw;
    }
    final cleaned = raw.startsWith('/') ? raw.substring(1) : raw;
    if (cleaned.startsWith('public/')) {
      return 'https://luckyenterprise.co/$cleaned';
    }
    return 'https://luckyenterprise.co/public/$cleaned';
  }

  static verticalSpace(double size) => SizedBox(height: size);
  static horizontalSpace(double size) => SizedBox(width: size);

  /// Displays a floating snackbar via [scaffoldMessengerKey] to avoid GetX
  /// overlay lookup issues on newer Flutter versions.
  static void showSnackBar(
    String title,
    String message, {
    Color backgroundColor = Colors.black87,
    Color textColor = Colors.white,
    Duration duration = const Duration(seconds: 3),
  }) {
    final messenger = scaffoldMessengerKey.currentState ??
        (Get.context != null ? ScaffoldMessenger.maybeOf(Get.context!) : null);
    if (messenger == null) return;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: backgroundColor,
          duration: duration,
          behavior: SnackBarBehavior.floating,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title.isNotEmpty)
                Text(
                  title,
                  style: TextStyle(
                    color: textColor,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (message.isNotEmpty)
                Text(
                  message,
                  style: TextStyle(color: textColor),
                ),
            ],
          ),
        ),
      );
  }

  /// Builds `invoice-<id>.pdf` fallback URL when [url] ends with `<id>.pdf`.
  static String? buildInvoiceFallbackUrl(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final segments = List<String>.from(uri.pathSegments);
    final last = segments.last;
    if (!RegExp(r'^\d+\.pdf$', caseSensitive: false).hasMatch(last)) {
      return null;
    }
    segments[segments.length - 1] = 'invoice-$last';
    return uri.replace(pathSegments: segments).toString();
  }

  /// Resolves [pdfUrl], falling back to `invoice-<id>.pdf` when the backend
  /// returns `<id>.pdf` (404) for invoices stored with the `invoice-` prefix.
  static Future<String> resolvePdfUrl(String pdfUrl, {Dio? dio}) async {
    final fallbackUrl = buildInvoiceFallbackUrl(pdfUrl);
    if (fallbackUrl == null) return pdfUrl;

    final client = dio ??
        Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
    final headOptions = Options(
      validateStatus: (status) => status != null && status < 500,
    );

    try {
      final primaryRes = await client.head(pdfUrl, options: headOptions);
      if (primaryRes.statusCode != null &&
          primaryRes.statusCode! >= 200 &&
          primaryRes.statusCode! < 300) {
        return pdfUrl;
      }
      if (primaryRes.statusCode == 404) {
        final fallbackRes = await client.head(fallbackUrl, options: headOptions);
        if (fallbackRes.statusCode != null &&
            fallbackRes.statusCode! >= 200 &&
            fallbackRes.statusCode! < 300) {
          return fallbackUrl;
        }
      }
    } catch (_) {
      // Fall back to the original URL if the HEAD probe fails.
    }
    return pdfUrl;
  }

  /// Appends a `v=<timestamp>` query parameter so external browsers do not
  /// serve a stale cached PDF when the server overwrites the same static file.
  static String appendCacheBuster(String url, {int? timestampMillis}) {
    final trimmed = url.trim();
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return trimmed;
    final query = Map<String, String>.from(uri.queryParameters);
    query['v'] =
        (timestampMillis ?? DateTime.now().millisecondsSinceEpoch).toString();
    return uri.replace(queryParameters: query).toString();
  }

  static Future<void> openPdfUrl(
    BuildContext context,
    String pdfUrl, {
    bool bustCache = false,
  }) async {
    final trimmedUrl = pdfUrl.trim();
    if (trimmedUrl.isEmpty) {
      showSnackBar('Error', 'PDF link is not available');
      return;
    }

    final navigator = Navigator.of(context, rootNavigator: true);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CircularProgressIndicator(color: Colors.blue),
      ),
    );

    await Future.delayed(const Duration(milliseconds: 300)); // ensure plugin initialized

    try {
      final resolvedUrl = await resolvePdfUrl(trimmedUrl);
      final parsed = Uri.tryParse(resolvedUrl);
      final isStaticNewPdf = parsed != null &&
          parsed.pathSegments.isNotEmpty &&
          parsed.pathSegments.last.toLowerCase() == 'new.pdf';
      final targetUrl = (bustCache || isStaticNewPdf)
          ? appendCacheBuster(resolvedUrl)
          : resolvedUrl;
      debugPrint('Opening PDF URL: $targetUrl');
      final Uri uri = Uri.parse(targetUrl);

      bool launched = false;
      if (await canLaunchUrl(uri)) {
        launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      }
      if (!launched) {
        launched = await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
        );
      }
      if (!launched) {
        showSnackBar('Error', 'Could not open PDF link');
      }
    } catch (e) {
      showSnackBar('Error', 'Error opening PDF: $e');
      debugPrint('Error opening PDF: $e');
    } finally {
      if (navigator.canPop()) {
        navigator.pop(); // close loader
      }
    }
  }
}
