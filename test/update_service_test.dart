import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nayroy_pos/update_service.dart';

void main() {
  test('GitHub Releases API returns the latest downloadable APK', () async {
    final updateInfo = await UpdateService.checkForUpdate(
      overrideCurrentVersion: '0.9.0',
      overrideCurrentCode: 1,
    );
    expect(updateInfo, isNotNull);
    expect(updateInfo!.tagName.substring(1), updateInfo.latestVersion);
    final sameVersion = await UpdateService.checkForUpdate(
      overrideCurrentVersion: updateInfo.latestVersion,
      overrideCurrentCode: 1,
    );
    expect(sameVersion, isNull);
    expect(updateInfo.downloadUrl, endsWith('.apk'));
    expect(updateInfo.fileSizeBytes, greaterThan(10 * 1024 * 1024));

    // 3. ทดสอบว่า URL ดาวน์โหลด APK บน GitHub Releases ใช้งานได้จริง (ตอบกลับ HTTP 200 และเริ่มด้วยไฟล์ ZIP/APK "PK")
    final client = HttpClient();
    try {
      final req = await client.getUrl(Uri.parse(updateInfo.downloadUrl));
      req.headers.set(HttpHeaders.userAgentHeader, 'NayRoyPOS');
      final res = await req.close();
      expect(res.statusCode, 200);
      final firstChunk = await res.first;
      // ไฟล์ APK เป็นไฟล์ ZIP จะขึ้นต้นด้วย bytes 'P' (0x50), 'K' (0x4B)
      expect(firstChunk.length, greaterThanOrEqualTo(2));
      expect(firstChunk[0], 0x50);
      expect(firstChunk[1], 0x4B);
    } finally {
      client.close(force: true);
    }
  });
}
