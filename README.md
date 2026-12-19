TOOLS-ENGINE / KYY SOSIAL
=========================

Berbagi file dan obrolan lokal antara iOS dan Android tanpa koneksi internet.

## Koneksi iOS dan Android

- Sambungkan kedua perangkat ke Wi-Fi atau hotspot yang sama.
- Aplikasi menemukan perangkat secara otomatis melalui Bonjour/NSD.
- Pesan dan file dikirim langsung melalui jaringan lokal; ukuran file maksimum 100 MB.
- File yang diterima di iOS tersimpan di `KYY-SOSIAL/RECEIVED_FILES` dalam Files.
- File yang diterima di Android tersimpan di `Android/data/com.kyysosial.app/files/KYY-SOSIAL/RECEIVED_FILES`.
- Port TCP lokal `45454` harus dapat diakses antarperangkat.

## Pengembangan

Untuk iOS, buka `Edhita.xcodeproj` dengan Xcode. Untuk Android:
```
$ cd android
$ bash gradlew assembleDebug
```

## Mojicon

[Icon images](/Edhita/Assets.xcassets/AppIcon.appiconset) are created by [Mojicon](https://mojicon.net/).

## Acknowledgments

- https://fonts.google.com/noto/specimen/Noto+Emoji
- https://github.com/JohnSundell/Ink
- https://github.com/siteline/SwiftUI-Introspect
- https://github.com/quanghits/GoogleMobileAds

## License

[The MIT license](/LICENSE)

## Author

[@tnantoka](https://twitter.com/tnantoka)

