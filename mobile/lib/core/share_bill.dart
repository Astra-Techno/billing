import 'package:share_plus/share_plus.dart';

import 'api.dart';
import 'format.dart';

/// Downloads the bill PDF with the sign-in token and opens the share sheet,
/// so the shop owner can send it on WhatsApp or anywhere else.
Future<void> shareBillPdf(ApiClient api, Map<String, dynamic> bill) async {
  final id = bill['id'];
  final number = '${bill['number'] ?? 'Bill-$id'}';
  final bytes = await api.download('invoice/$id/pdf');
  final fileName = '${number.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.pdf';
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName),
      ],
      fileNameOverrides: [fileName],
      text:
          'Bill $number for ${inr(bill['total'])}. Thank you for shopping with us!',
    ),
  );
}
