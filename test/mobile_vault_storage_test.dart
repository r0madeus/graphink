import 'package:flutter_test/flutter_test.dart';
import 'package:graphink/vault/mobile_vault_storage.dart';

void main() {
  group('MobileVaultStorage.parseAndroidTreeUri', () {
    test('decodes primary external storage tree URIs', () {
      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FVault',
        ),
        '/storage/emulated/0/Documents/Vault',
      );

      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/primary%3A',
        ),
        '/storage/emulated/0',
      );
    });

    test('decodes deeply nested folders and strips /document suffix', () {
      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/primary%3AObsidian%2FWork%2FNotes%2F2026',
        ),
        '/storage/emulated/0/Obsidian/Work/Notes/2026',
      );

      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FVault/document/primary%3ADocuments%2FVault',
        ),
        '/storage/emulated/0/Documents/Vault',
      );
    });

    test('decodes URL-encoded spaces and Unicode characters', () {
      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/primary%3AMy%20Notes%2F%C3%96rnek%20Kasa%2F%C5%9Eehir',
        ),
        '/storage/emulated/0/My Notes/Örnek Kasa/Şehir',
      );
    });

    test('handles home: and SD card volume IDs', () {
      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/home%3AVault%2FSub',
        ),
        '/storage/emulated/0/Documents/Vault/Sub',
      );

      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/home%3A',
        ),
        '/storage/emulated/0/Documents',
      );

      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/1A2B-3C4D%3AObsidian%2FNotes',
        ),
        '/storage/1A2B-3C4D/Obsidian/Notes',
      );

      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.android.externalstorage.documents/tree/raw%3A%2Fstorage%2Femulated%2F0%2FCustomVault',
        ),
        '/storage/emulated/0/CustomVault',
      );
    });

    test('passes non-content paths and unrecognized URIs through unchanged', () {
      expect(
        MobileVaultStorage.parseAndroidTreeUri('/storage/emulated/0/Vault'),
        '/storage/emulated/0/Vault',
      );
      expect(
        MobileVaultStorage.parseAndroidTreeUri('/home/alice/notes/vault'),
        '/home/alice/notes/vault',
      );
      expect(
        MobileVaultStorage.parseAndroidTreeUri(r'C:\Users\alice\Vault'),
        r'C:\Users\alice\Vault',
      );
      expect(
        MobileVaultStorage.parseAndroidTreeUri(
          'content://com.example.provider/unknown/item',
        ),
        'content://com.example.provider/unknown/item',
      );
    });
  });

  group('MobileVaultStorage helpers on non-Android host', () {
    test('ensureStorageAccess returns true on non-Android', () async {
      expect(await MobileVaultStorage.ensureStorageAccess(), isTrue);
    });

    test('resolveVaultPath resolves content URIs and passes plain paths through', () async {
      expect(
        await MobileVaultStorage.resolveVaultPath('/tmp/my-vault'),
        '/tmp/my-vault',
      );
      expect(
        await MobileVaultStorage.resolveVaultPath(
          'content://com.android.externalstorage.documents/tree/primary%3ADocuments%2FVault',
        ),
        '/storage/emulated/0/Documents/Vault',
      );
    });
  });
}
