import 'dart:convert';
import 'dart:typed_data';

/// Lightweight pure-Dart symmetric crypto helper matching Legado 3.0's
/// `java.createSymmetricCrypto(transformation, key, iv)` for AES modes.
///
/// Supports AES-128 / AES-192 / AES-256 with CBC or ECB mode and
/// NoPadding / PKCS5Padding / PKCS7Padding / ZeroPadding.
class SymmetricCrypto {
  SymmetricCrypto({
    required this.transformation,
    required Object? key,
    Object? iv,
  })  : _key = _coerceBytes(key),
        _iv = iv == null ? null : _coerceBytes(iv) {
    final parsed = _parseTransformation(transformation);
    algorithm = parsed.algorithm;
    mode = parsed.mode;
    padding = parsed.padding;
    if (algorithm != 'AES') {
      throw UnsupportedError('Unsupported cipher algorithm: $algorithm');
    }
    if (mode != 'CBC' && mode != 'ECB') {
      throw UnsupportedError('Unsupported cipher mode: $mode');
    }
    if (padding != 'NOPADDING' &&
        padding != 'PKCS5PADDING' &&
        padding != 'PKCS7PADDING' &&
        padding != 'ZEROPADDING') {
      throw UnsupportedError('Unsupported cipher padding: $padding');
    }
    if (_key.length != 16 && _key.length != 24 && _key.length != 32) {
      throw ArgumentError.value(
        _key.length,
        'key',
        'AES key length must be 16, 24, or 32 bytes',
      );
    }
    if (mode == 'CBC') {
      final resolvedIv = _iv ?? Uint8List(16);
      if (resolvedIv.length != 16) {
        throw ArgumentError.value(
          resolvedIv.length,
          'iv',
          'AES-CBC IV length must be 16 bytes',
        );
      }
      _effectiveIv = resolvedIv;
    } else {
      _effectiveIv = Uint8List(0);
    }
    _rounds = switch (_key.length) {
      16 => 10,
      24 => 12,
      _ => 14,
    };
    _roundKeys = _expandKey(_key, _rounds);
  }

  final String transformation;
  final Uint8List _key;
  final Uint8List? _iv;
  late final String algorithm;
  late final String mode;
  late final String padding;
  late final Uint8List _effectiveIv;
  late final int _rounds;
  late final Uint8List _roundKeys;

  static ({String algorithm, String mode, String padding}) _parseTransformation(
    String raw,
  ) {
    final parts = raw.trim().split('/');
    final alg = parts.isNotEmpty && parts[0].trim().isNotEmpty
        ? parts[0].trim().toUpperCase()
        : 'AES';
    final mode = parts.length > 1 && parts[1].trim().isNotEmpty
        ? parts[1].trim().toUpperCase()
        : 'ECB';
    final padding = parts.length > 2 && parts[2].trim().isNotEmpty
        ? parts[2].trim().toUpperCase()
        : 'PKCS5PADDING';
    return (algorithm: alg, mode: mode, padding: padding);
  }

  static Uint8List _coerceBytes(Object? raw) {
    if (raw is Uint8List) return raw;
    if (raw is List<int>) return Uint8List.fromList(raw);
    if (raw is List) {
      return Uint8List.fromList(
        raw.map((e) => e is num ? e.toInt() & 0xFF : 0).toList(growable: false),
      );
    }
    return Uint8List.fromList(utf8.encode(raw?.toString() ?? ''));
  }

  Uint8List decryptBytes(Uint8List ciphertext) {
    if (ciphertext.isEmpty) return Uint8List(0);
    if (ciphertext.length % 16 != 0) {
      throw ArgumentError(
        'AES ciphertext length must be a multiple of 16 bytes, got ${ciphertext.length}',
      );
    }
    final out = Uint8List(ciphertext.length);
    final block = Uint8List(16);
    var prev = mode == 'CBC' ? Uint8List.fromList(_effectiveIv) : null;
    for (var off = 0; off < ciphertext.length; off += 16) {
      final dec = _decryptBlock(ciphertext, off, block);
      if (prev != null) {
        for (var i = 0; i < 16; i++) {
          out[off + i] = dec[i] ^ prev[i];
        }
        prev = Uint8List.sublistView(ciphertext, off, off + 16);
      } else {
        out.setRange(off, off + 16, dec);
      }
    }
    return _unpad(out);
  }

  Uint8List encryptBytes(Uint8List plaintext) {
    final padded = _pad(plaintext);
    final out = Uint8List(padded.length);
    final block = Uint8List(16);
    var prev = mode == 'CBC' ? Uint8List.fromList(_effectiveIv) : null;
    for (var off = 0; off < padded.length; off += 16) {
      if (prev != null) {
        for (var i = 0; i < 16; i++) {
          block[i] = padded[off + i] ^ prev[i];
        }
      } else {
        block.setRange(0, 16, padded, off);
      }
      final enc = _encryptBlock(block);
      out.setRange(off, off + 16, enc);
      if (prev != null) {
        prev = enc;
      }
    }
    return out;
  }

  Uint8List _pad(Uint8List input) {
    if (padding == 'NOPADDING') {
      if (input.length % 16 != 0) {
        throw ArgumentError(
          'NoPadding AES plaintext length must be a multiple of 16 bytes',
        );
      }
      return input;
    }
    final rem = input.length % 16;
    if (padding == 'ZEROPADDING') {
      if (rem == 0) return input;
      final out = Uint8List(input.length + (16 - rem));
      out.setRange(0, input.length, input);
      return out;
    }
    final padLen = 16 - rem;
    final out = Uint8List(input.length + padLen);
    out.setRange(0, input.length, input);
    for (var i = input.length; i < out.length; i++) {
      out[i] = padLen;
    }
    return out;
  }

  Uint8List _unpad(Uint8List input) {
    if (input.isEmpty || padding == 'NOPADDING') return input;
    if (padding == 'ZEROPADDING') {
      var end = input.length;
      while (end > 0 && input[end - 1] == 0) {
        end--;
      }
      return Uint8List.sublistView(input, 0, end);
    }
    final padLen = input[input.length - 1];
    if (padLen < 1 || padLen > 16 || padLen > input.length) {
      throw const FormatException('Invalid PKCS padding');
    }
    for (var i = input.length - padLen; i < input.length; i++) {
      if (input[i] != padLen) {
        throw const FormatException('Invalid PKCS padding bytes');
      }
    }
    return Uint8List.sublistView(input, 0, input.length - padLen);
  }

  static final Uint8List _sbox = _buildSbox();
  static final Uint8List _invSbox = _buildInvSbox();
  static const List<int> _rcon = <int>[
    0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80, 0x1b, 0x36,
  ];

  static Uint8List _buildSbox() {
    final sbox = Uint8List(256);
    var p = 1;
    var q = 1;
    do {
      p = p ^ (p << 1) ^ ((p & 0x80) != 0 ? 0x1b : 0);
      p &= 0xff;
      q ^= q << 1;
      q ^= q << 2;
      q ^= q << 4;
      q ^= (q & 0x80) != 0 ? 0x09 : 0;
      q &= 0xff;
      final x = q ^
          ((q << 1) | (q >>> 7)) ^
          ((q << 2) | (q >>> 6)) ^
          ((q << 3) | (q >>> 5)) ^
          ((q << 4) | (q >>> 4));
      sbox[p] = (x ^ 0x63) & 0xff;
    } while (p != 1);
    sbox[0] = 0x63;
    return sbox;
  }

  static Uint8List _buildInvSbox() {
    final inv = Uint8List(256);
    for (var i = 0; i < 256; i++) {
      inv[_sbox[i]] = i;
    }
    return inv;
  }

  static int _xtime(int a) => ((a << 1) ^ ((a & 0x80) != 0 ? 0x1b : 0)) & 0xff;

  static int _gfMul(int a, int b) {
    var x = a;
    var y = b;
    var r = 0;
    for (var i = 0; i < 8; i++) {
      if ((y & 1) != 0) r ^= x;
      x = _xtime(x);
      y >>>= 1;
    }
    return r;
  }

  static Uint8List _expandKey(Uint8List key, int rounds) {
    final keyLen = key.length;
    final total = (rounds + 1) * 16;
    final w = Uint8List(total);
    w.setRange(0, keyLen, key);
    var rconIdx = 0;
    for (var off = keyLen; off < total; off += 4) {
      var t0 = w[off - 4];
      var t1 = w[off - 3];
      var t2 = w[off - 2];
      var t3 = w[off - 1];
      if (off % keyLen == 0) {
        final tmp = t0;
        t0 = _sbox[t1] ^ _rcon[rconIdx++];
        t1 = _sbox[t2];
        t2 = _sbox[t3];
        t3 = _sbox[tmp];
      } else if (keyLen == 32 && off % keyLen == 16) {
        t0 = _sbox[t0];
        t1 = _sbox[t1];
        t2 = _sbox[t2];
        t3 = _sbox[t3];
      }
      w[off] = w[off - keyLen] ^ t0;
      w[off + 1] = w[off - keyLen + 1] ^ t1;
      w[off + 2] = w[off - keyLen + 2] ^ t2;
      w[off + 3] = w[off - keyLen + 3] ^ t3;
    }
    return w;
  }

  Uint8List _encryptBlock(Uint8List input) {
    final s = Uint8List(16);
    final t = Uint8List(16);
    final rk = _roundKeys;
    for (var i = 0; i < 16; i++) {
      s[i] = input[i] ^ rk[i];
    }
    for (var r = 1; r <= _rounds; r++) {
      // SubBytes + ShiftRows
      t[0] = _sbox[s[0]];
      t[1] = _sbox[s[5]];
      t[2] = _sbox[s[10]];
      t[3] = _sbox[s[15]];
      t[4] = _sbox[s[4]];
      t[5] = _sbox[s[9]];
      t[6] = _sbox[s[14]];
      t[7] = _sbox[s[3]];
      t[8] = _sbox[s[8]];
      t[9] = _sbox[s[13]];
      t[10] = _sbox[s[2]];
      t[11] = _sbox[s[7]];
      t[12] = _sbox[s[12]];
      t[13] = _sbox[s[1]];
      t[14] = _sbox[s[6]];
      t[15] = _sbox[s[11]];
      final ro = r * 16;
      if (r < _rounds) {
        for (var c = 0; c < 16; c += 4) {
          final a0 = t[c];
          final a1 = t[c + 1];
          final a2 = t[c + 2];
          final a3 = t[c + 3];
          final xr = a0 ^ a1 ^ a2 ^ a3;
          s[c] = a0 ^ xr ^ _xtime(a0 ^ a1) ^ rk[ro + c];
          s[c + 1] = a1 ^ xr ^ _xtime(a1 ^ a2) ^ rk[ro + c + 1];
          s[c + 2] = a2 ^ xr ^ _xtime(a2 ^ a3) ^ rk[ro + c + 2];
          s[c + 3] = a3 ^ xr ^ _xtime(a3 ^ a0) ^ rk[ro + c + 3];
        }
      } else {
        for (var i = 0; i < 16; i++) {
          s[i] = t[i] ^ rk[ro + i];
        }
      }
    }
    return s;
  }

  Uint8List _decryptBlock(Uint8List input, int offset, Uint8List out) {
    final s = Uint8List(16);
    final t = Uint8List(16);
    final rk = _roundKeys;
    final lastOff = _rounds * 16;
    for (var i = 0; i < 16; i++) {
      s[i] = input[offset + i] ^ rk[lastOff + i];
    }
    for (var r = _rounds - 1; r >= 0; r--) {
      // InvShiftRows + InvSubBytes
      t[0] = _invSbox[s[0]];
      t[1] = _invSbox[s[13]];
      t[2] = _invSbox[s[10]];
      t[3] = _invSbox[s[7]];
      t[4] = _invSbox[s[4]];
      t[5] = _invSbox[s[1]];
      t[6] = _invSbox[s[14]];
      t[7] = _invSbox[s[11]];
      t[8] = _invSbox[s[8]];
      t[9] = _invSbox[s[5]];
      t[10] = _invSbox[s[2]];
      t[11] = _invSbox[s[15]];
      t[12] = _invSbox[s[12]];
      t[13] = _invSbox[s[9]];
      t[14] = _invSbox[s[6]];
      t[15] = _invSbox[s[3]];
      final ro = r * 16;
      if (r > 0) {
        for (var i = 0; i < 16; i++) {
          t[i] ^= rk[ro + i];
        }
        for (var c = 0; c < 16; c += 4) {
          final a0 = t[c];
          final a1 = t[c + 1];
          final a2 = t[c + 2];
          final a3 = t[c + 3];
          s[c] = _gfMul(a0, 0x0e) ^
              _gfMul(a1, 0x0b) ^
              _gfMul(a2, 0x0d) ^
              _gfMul(a3, 0x09);
          s[c + 1] = _gfMul(a0, 0x09) ^
              _gfMul(a1, 0x0e) ^
              _gfMul(a2, 0x0b) ^
              _gfMul(a3, 0x0d);
          s[c + 2] = _gfMul(a0, 0x0d) ^
              _gfMul(a1, 0x09) ^
              _gfMul(a2, 0x0e) ^
              _gfMul(a3, 0x0b);
          s[c + 3] = _gfMul(a0, 0x0b) ^
              _gfMul(a1, 0x0d) ^
              _gfMul(a2, 0x09) ^
              _gfMul(a3, 0x0e);
        }
      } else {
        for (var i = 0; i < 16; i++) {
          out[i] = t[i] ^ rk[ro + i];
        }
      }
    }
    return out;
  }
}
