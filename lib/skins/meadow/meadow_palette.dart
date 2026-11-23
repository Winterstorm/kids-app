import 'dart:ui';

/// Pastel take on a naive gouache landscape: sky, clouds, green hills, pines and a flowery meadow.
abstract final class MeadowPalette {
  static const ink = Color(0xFF6B6470); // soft plum-grey instead of black
  static const sky = Color(0xFFC6E6F5);
  static const skyStroke = Color(0x22FFFFFF);
  static const cloud = Color(0xFFFFFDF8);
  static const cloudShade = Color(0xFFEAF2F8);
  static const mountainBack = Color(0xFFA9D9BC);
  static const mountainFront = Color(0xFFBDE5C8);
  static const mountainShade = Color(0xFF9BCFB0);
  static const mountainStroke = Color(0x26FFFFFF);
  static const pine = Color(0xFF86BFA4);
  static const pineDark = Color(0xFF74AE93);
  static const meadow = Color(0xFFD5F0BE);
  static const grass = Color(0xFFB2DE9A);
  static const flowerWhite = Color(0xFFFFFFFF);
  static const flowerCenter = Color(0xFFFFE6A0);

  static const duckBody = Color(0xFFFFFCF5);
  static const beak = Color(0xFFFFC09A);
  static const cap = Color(0xFFF6B1B4);
  static const capBrim = Color(0xFFE99A9F);
  static const blush = Color(0x66F7A8B0);
  static const sun = Color(0xFFFFE49A);
  static const sunRay = Color(0xFFFFD98A);
  static const stem = Color(0xFF94CFA3);

  static const birds = <Color>[
    Color(0xFF8E9CC4), // dusty blue
    Color(0xFFF2B5C4), // pink
    Color(0xFFA9CFEA), // sky
    Color(0xFFC7B6E3), // lilac
    Color(0xFFF7CFA0), // apricot
  ];

  static const petals = <Color>[
    Color(0xFFF7B8CC),
    Color(0xFFCDB9E8),
    Color(0xFFFFE29E),
    Color(0xFFAED9F5),
    Color(0xFFFFC7A8),
  ];
}
