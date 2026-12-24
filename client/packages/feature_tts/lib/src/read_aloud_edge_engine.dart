import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:feature_tts/src/tts_audio_helpers.dart';
import 'package:feature_tts/src/tts_engine_port.dart';
import 'package:flutter/services.dart';

/// Microsoft Edge ReadAloud ("大声朗读") WebSocket TTS engine.
class ReadAloudEdgeEngine
    implements TtsEnginePort, TtsPrefetchCapable, TtsAudioSessionCapable {
  ReadAloudEdgeEngine({
    this.voice = 'zh-CN-XiaoxiaoNeural',
    this.pitch = '+0Hz',
    Future<Uint8List> Function(String text, double rate)? synthesizer,
    AudioPlayer? player,
  }) : _synthesizer = synthesizer,
       _injectedPlayer = player;

  static const String trustedClientToken = '6A5AA1D4EAFF4E9FB37E23D68491D6F4';
  static const String _chromiumMajorVersion = '143';
  static const String _chromiumFullVersion = '143.0.3650.75';
  static const String secMsGecVersion = '2-$_chromiumFullVersion';
  static const int _winEpochSeconds = 11644473600;
  static const int _fiveMinutesSeconds = 300;
  static const int _u32Mask = 0xFFFFFFFF;
  static const String _userAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/$_chromiumMajorVersion.0.0.0 '
      'Safari/537.36 Edg/$_chromiumMajorVersion.0.0.0';

  static double _clockSkewSeconds = 0.0;

  static const List<int> _sha256Initial = <int>[
    0x6A09E667,
    0xBB67AE85,
    0x3C6EF372,
    0xA54FF53A,
    0x510E527F,
    0x9B05688C,
    0x1F83D9AB,
    0x5BE0CD19,
  ];
  static const List<int> _sha256State = <int>[
    0xFD9FBEA2,
    0x91243CE7,
    0xBE499094,
    0xCD2E1E0A,
    0x6C006F49,
    0x04BD35AB,
    0xFEB0A7E4,
    0x03EFFBD2,
  ];
  static const List<int> _sha256Schedule = <int>[
    0xEB24BF9E,
    0x1558691F,
    0xA0C09EE2,
    0x0CFA32BA,
    0xA622EE8C,
    0xD1DD9491,
    0xC0DD25A0,
    0xF9E70AB6,
    0xF0C31573,
    0x7058CE4E,
    0x7188E606,
    0x00E5AB33,
    0xD258B060,
    0x72766564,
  ];
  static const List<int> _sha256RoundConstants = <int>[
    0x428A2F98,
    0x71374491,
    0xB5C0FBCF,
    0xE9B5DBA5,
    0x3956C25B,
    0x59F111F1,
    0x923F82A4,
    0xAB1C5ED5,
    0xD807AA98,
    0x12835B01,
    0x243185BE,
    0x550C7DC3,
    0x72BE5D74,
    0x80DEB1FE,
    0x9BDC06A7,
    0xC19BF174,
    0xE49B69C1,
    0xEFBE4786,
    0x0FC19DC6,
    0x240CA1CC,
    0x2DE92C6F,
    0x4A7484AA,
    0x5CB0A9DC,
    0x76F988DA,
    0x983E5152,
    0xA831C66D,
    0xB00327C8,
    0xBF597FC7,
    0xC6E00BF3,
    0xD5A79147,
    0x06CA6351,
    0x14292967,
    0x27B70A85,
    0x2E1B2138,
    0x4D2C6DFC,
    0x53380D13,
    0x650A7354,
    0x766A0ABB,
    0x81C2C92E,
    0x92722C85,
    0xA2BFE8A1,
    0xA81A664B,
    0xC24B8B70,
    0xC76C51A3,
    0xD192E819,
    0xD6990624,
    0xF40E3585,
    0x106AA070,
    0x19A4C116,
    0x1E376C08,
    0x2748774C,
    0x34B0BCB5,
    0x391C0CB3,
    0x4ED8AA4A,
    0x5B9CCA4F,
    0x682E6FF3,
    0x748F82EE,
    0x78A5636F,
    0x84C87814,
    0x8CC70208,
    0x90BEFFFA,
    0xA4506CEB,
    0xBEF9A3F7,
    0xC67178F2,
  ];
  static const int _sha256Adjustment = 0xC9DC06A7;
  static final List<int> _sha256BlockConstants = <int>[
    ..._sha256RoundConstants.sublist(0, 14),
    _sha256Adjustment,
    ..._sha256RoundConstants.sublist(15),
  ];
  static const int _sha256Sigma0Adjustment = 0x059C0B80;
  static const int _sha256Sigma1Adjustment = 0x000B92C0;

  static const List<(int, int)> _cs64Coefficients = <(int, int)>[
    (0xE82E91B1, 0xB32700D0),
    (0x44DE24C6, 0x88DFF51D),
    (0x3BEB65BC, 0x29514038),
    (0xC89C5933, 0xB328CBDF),
    (0x8D1EC211, 0xD405B4D5),
    (0x314EF5D5, 0x26E55F3C),
    (0xE92491B1, 0x607801C6),
    (0xF0A5B9D5, 0x82B2C1FB),
    (0x06064CF3, 0xFA51A3DA),
    (0xDA79FA60, 0x207CC464),
    (0xBED20560, 0x3C3C74F3),
    (0x89F9C9F8, 0xD2D14B61),
    (0x35FA38C6, 0xBB04A2C1),
    (0xCB49E3C6, 0xC5626167),
  ];
  static const int _cs64Factor = 0x82893933;
  static const int _cs64Adjustment0 = 0xF2F90B1A;
  static const int _cs64Adjustment1 = 0x0B1A0000;

  final String voice;
  final String pitch;
  final Future<Uint8List> Function(String text, double rate)? _synthesizer;
  final AudioPlayer? _injectedPlayer;

  AudioPlayer? _ownedPlayer;
  HttpClient? _sharedHttpClient;
  VoidCallback? _onCompletion;
  ValueChanged<String>? _onError;
  StreamSubscription<void>? _completeSub;
  int _speakToken = 0;
  final TtsAudioByteCache _byteCache = TtsAudioByteCache();
  bool _backgroundPlay = true;
  bool _allowSimultaneousPlay = false;

  @override
  TtsEngineKind get kind => TtsEngineKind.readAloudEdge;

  @override
  void setCompletionHandler(VoidCallback? handler) {
    _onCompletion = handler;
  }

  @override
  void setErrorHandler(ValueChanged<String>? handler) {
    _onError = handler;
  }

  static int _rotr32(int value, int shift) {
    final v = value & _u32Mask;
    return ((v >>> shift) | ((v << (32 - shift)) & _u32Mask)) & _u32Mask;
  }

  static int _rol16(int value) {
    final v = value & _u32Mask;
    return (((v << 16) & _u32Mask) | (v >>> 16)) & _u32Mask;
  }

  static int _sigma0(int value) {
    return (_rotr32(value, 7) ^ _rotr32(value, 18) ^ ((value & _u32Mask) >>> 3)) &
        _u32Mask;
  }

  static int _sigma1(int value) {
    return (_rotr32(value, 17) ^
            _rotr32(value, 19) ^
            ((value & _u32Mask) >>> 10)) &
        _u32Mask;
  }

  static List<int> _wordsLe4Even(Uint8List data) {
    final padLen = (-data.length % 4 + 4) % 4;
    final totalLen = data.length + padLen;
    if (totalLen == 0) {
      return const <int>[];
    }
    final padded = Uint8List(totalLen)..setAll(0, data);
    final bd = ByteData.sublistView(padded);
    final words = <int>[
      for (var offset = 0; offset < totalLen; offset += 4)
        bd.getUint32(offset, Endian.little),
    ];
    if (words.length.isOdd) {
      words.add(0);
    }
    return words;
  }

  static void _expandSha256Schedule(List<int> words, [int firstWord = 16]) {
    for (var index = firstWord; index < 64; index++) {
      final s1 = _sigma1(words[index - 2]);
      final s0 = _sigma0(words[index - 15]);
      words.add((s1 + words[index - 7] + s0 + words[index - 16]) & _u32Mask);
    }
  }

  static List<int> _sha256Rounds(
    List<int> state,
    List<int> words, {
    int firstRound = 0,
  }) {
    var a = state[0];
    var b = state[1];
    var c = state[2];
    var d = state[3];
    var e = state[4];
    var f = state[5];
    var g = state[6];
    var h = state[7];
    final constants = firstRound == 14
        ? _sha256BlockConstants
        : _sha256RoundConstants;
    for (var index = firstRound; index < 64; index++) {
      final s1 = _rotr32(e, 6) ^ _rotr32(e, 11) ^ _rotr32(e, 25);
      final ch = g ^ (e & (f ^ g));
      final t1 = (h + s1 + ch + constants[index] + words[index]) & _u32Mask;
      final s0 = _rotr32(a, 2) ^ _rotr32(a, 13) ^ _rotr32(a, 22);
      final maj = (a & b) | (c & (a | b));
      final t2 = (s0 + maj) & _u32Mask;
      h = g;
      g = f;
      f = e;
      e = (d + t1) & _u32Mask;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & _u32Mask;
    }
    return <int>[a, b, c, d, e, f, g, h];
  }

  static List<int> _sha256Init(Uint8List prefix7) {
    final words = List<int>.filled(14, 0, growable: true);
    words.add((prefix7[0] << 16) | (prefix7[1] << 8) | prefix7[2]);
    words.add(
      (prefix7[3] << 24) | (prefix7[4] << 16) | (prefix7[5] << 8) | prefix7[6],
    );
    for (var index = 16; index < 30; index++) {
      var value = _sha256Schedule[index - 16];
      if (index - 2 >= 14) {
        final s1 = _sigma1(words[index - 2]);
        value += index == 16 ? (s1 ^ _sha256Sigma1Adjustment) : s1;
      }
      if (index - 7 >= 14) {
        value += words[index - 7];
      }
      if (index - 15 >= 14) {
        final s0 = _sigma0(words[index - 15]);
        value += index == 29 ? (s0 ^ _sha256Sigma0Adjustment) : s0;
      }
      words.add(value & _u32Mask);
    }
    words.add(
      (_sigma1(words[28]) +
              words[23] +
              _sigma0(words[15]) +
              words[14] +
              _sha256Adjustment -
              _sha256RoundConstants[14]) &
          _u32Mask,
    );
    _expandSha256Schedule(words, 31);
    final working = _sha256Rounds(_sha256State, words, firstRound: 14);
    return <int>[
      for (var i = 0; i < 8; i++) (_sha256Initial[i] + working[i]) & _u32Mask,
    ];
  }

  static Uint8List _sha256Digest(Uint8List data) {
    if (data.length < 7) {
      throw ArgumentError('Token payload must contain at least seven bytes');
    }
    final length = 57 + data.length;
    final zeroPadLen = ((55 - length) % 64 + 64) % 64;
    final rest = data.sublist(7);
    final padded = Uint8List(rest.length + 1 + zeroPadLen + 8)
      ..setAll(0, rest)
      ..[rest.length] = 0x80;
    final tailView = ByteData.sublistView(padded, padded.length - 8);
    tailView.setUint64(0, length * 8, Endian.big);

    var state = _sha256Init(data.sublist(0, 7));
    for (var offset = 0; offset < padded.length; offset += 64) {
      final chunkView = ByteData.sublistView(padded, offset, offset + 64);
      final words = <int>[
        for (var i = 0; i < 64; i += 4) chunkView.getUint32(i, Endian.big),
      ];
      _expandSha256Schedule(words);
      final working = _sha256Rounds(state, words);
      state = <int>[
        for (var i = 0; i < 8; i++) (state[i] + working[i]) & _u32Mask,
      ];
    }

    final out = Uint8List(32);
    final outView = ByteData.sublistView(out);
    for (var i = 0; i < 8; i++) {
      outView.setUint32(i * 4, state[i], Endian.big);
    }
    return out;
  }

  static (int, int) _cs64Digest(Uint8List data, Uint8List digest) {
    final digestView = ByteData.sublistView(digest);
    final keyA = digestView.getUint32(0, Endian.little) | 1;
    final keyB = digestView.getUint32(4, Endian.little) | 1;
    final factor0 = (keyA * _cs64Factor) & _u32Mask;
    final factor1 = (keyB * _cs64Factor) & _u32Mask;

    final terms = <int>[
      for (var i = 0; i < _cs64Coefficients.length; i++)
        (_cs64Coefficients[i].$1 * (i.isEven ? factor0 : factor1)) & _u32Mask,
    ];
    final offsets = <int>[
      for (final pair in _cs64Coefficients) pair.$2,
    ];

    final prefixed = Uint8List(data.length + 1)..setAll(1, data);
    final words = _wordsLe4Even(prefixed);
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      var term = word * (index.isEven ? keyA : keyB);
      var offset = _rol16(word) * (index.isEven ? 0xEF0569FB : 0xC31713DB);
      if (index == 0) {
        term += _cs64Adjustment0 * factor0;
        offset += _cs64Adjustment1;
      }
      terms.add(term & _u32Mask);
      offsets.add(offset & _u32Mask);
    }

    var swapAcc = 0;
    var swapLast = 0;
    var state = 0;
    var acc = 0;
    for (var index = 0; index < terms.length; index += 2) {
      final x = terms[index];
      final y = terms[index + 1];
      var t = _rol16((offsets[index] + x) & _u32Mask);
      var q = (t * 0x76F50F34) & _u32Mask;
      swapAcc = (swapAcc + ((_rol16(q) * 0xC3EFEA97 + q) & _u32Mask)) & _u32Mask;
      t = _rol16((offsets[index + 1] + y) & _u32Mask);
      q = (t * 0x1881CE3C) & _u32Mask;
      swapLast = (_rol16(q) * 0x35BD1EC9 + q) & _u32Mask;
      swapAcc = (swapAcc + swapLast) & _u32Mask;

      state = (state * keyA + x) & _u32Mask;
      state = (_rol16(state) * 0xCF98B111) & _u32Mask;
      state = (_rol16(state) * 0x87085B9F) & _u32Mask;
      state = (_rol16(state) * 0x12CEB96D) & _u32Mask;
      state = (_rol16(state) * 0x257E1D83) & _u32Mask;
      acc = (acc + state) & _u32Mask;
      t = (state * keyB + y) & _u32Mask;
      t = (_rol16(t) * 0xA27416F5) & _u32Mask;
      t = (_rol16(t) * 0xD38396FF) & _u32Mask;
      state = (_rol16((_rol16(t) * 0x7C932B89) & _u32Mask) * 0xBFA49F69) &
          _u32Mask;
      acc = (acc + state) & _u32Mask;
    }
    return (swapLast ^ state, swapAcc ^ acc);
  }

  static String _toUpperHex(Uint8List bytes) {
    final buf = StringBuffer();
    for (final b in bytes) {
      buf.write(b.toRadixString(16).padLeft(2, '0').toUpperCase());
    }
    return buf.toString();
  }

  /// Computes the rolling 5-minute `Sec-MS-GEC` v2 handshake token (`CS64-SHA256`)
  /// required by Microsoft's ReadAloud WebSocket endpoint.
  static String generateSecMsGec([DateTime? utcNow]) {
    final unixSeconds = utcNow != null
        ? (utcNow.toUtc().millisecondsSinceEpoch / 1000.0)
        : (DateTime.now().toUtc().millisecondsSinceEpoch / 1000.0 +
              _clockSkewSeconds);
    final winSeconds = unixSeconds.floor() + _winEpochSeconds;
    final aligned = winSeconds - (winSeconds % _fiveMinutesSeconds);
    final ticks = BigInt.from(aligned) * BigInt.from(10000000);
    final payload = ascii.encode('${ticks.toString()}$trustedClientToken');
    final digest = _sha256Digest(payload);
    final (cs0, cs1) = _cs64Digest(payload, digest);
    final csBytes = Uint8List(8);
    ByteData.sublistView(csBytes)
      ..setUint32(0, cs0, Endian.little)
      ..setUint32(4, cs1, Endian.little);
    return '${_toUpperHex(csBytes)}-${_toUpperHex(digest)}';
  }

  static String _randomHex32({bool uppercase = false}) {
    final rng = math.Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final raw = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return uppercase ? raw.toUpperCase() : raw;
  }

  static String _edgeTimestampString([DateTime? utcNow]) {
    const weekdays = <String>[
      'Mon',
      'Tue',
      'Wed',
      'Thu',
      'Fri',
      'Sat',
      'Sun',
    ];
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final dt = (utcNow ?? DateTime.now().toUtc()).toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${weekdays[dt.weekday - 1]} ${months[dt.month - 1]} '
        '${two(dt.day)} ${dt.year} '
        '${two(dt.hour)}:${two(dt.minute)}:${two(dt.second)} '
        'GMT+0000 (Coordinated Universal Time)';
  }

  static void _calibrateClockSkewFromHeaders(HttpHeaders headers) {
    final dateHeader = headers.value(HttpHeaders.dateHeader);
    if (dateHeader == null || dateHeader.isEmpty) {
      return;
    }
    try {
      final serverUtc = HttpDate.parse(dateHeader).toUtc();
      final localUtc = DateTime.now().toUtc();
      _clockSkewSeconds =
          serverUtc.difference(localUtc).inMilliseconds / 1000.0;
    } catch (_) {
      // Ignore malformed Date headers.
    }
  }

  static String _escapeXml(String raw) {
    return raw
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String buildSsml({
    required String text,
    required String voice,
    required double rate,
    String pitch = '+0Hz',
  }) {
    final pct = ((rate - 1.0) * 100).round().clamp(-50, 150);
    final rateAttr = pct >= 0 ? '+$pct%' : '$pct%';
    final safePitch = pitch.trim().isEmpty ? '+0Hz' : pitch.trim();
    final safeVoice = voice.trim().isEmpty
        ? 'zh-CN-XiaoxiaoNeural'
        : voice.trim();
    final lang = safeVoice.split('-').take(2).join('-');
    return "<speak version='1.0' xmlns='http://www.w3.org/2001/10/synthesis' "
        "xml:lang='${lang.isEmpty ? 'zh-CN' : lang}'>"
        "<voice name='${_escapeXml(safeVoice)}'>"
        "<prosody pitch='${_escapeXml(safePitch)}' rate='$rateAttr' volume='+0%'>"
        '${_escapeXml(text)}'
        '</prosody></voice></speak>';
  }

  /// Extracts audio payload bytes from an Edge ReadAloud binary WebSocket frame.
  static Uint8List extractAudioFromBinaryFrame(List<int> frame) {
    if (frame.length < 2) return Uint8List(0);
    final headerLen = (frame[0] << 8) | frame[1];
    final bodyOffset = 2 + headerLen;
    if (headerLen <= 0 || bodyOffset >= frame.length) {
      return Uint8List(0);
    }
    final headerText = utf8.decode(
      frame.sublist(2, bodyOffset),
      allowMalformed: true,
    );
    if (!RegExp(r'(?:^|\r?\n)Path:audio(?:\r?\n|$)').hasMatch(headerText)) {
      return Uint8List(0);
    }
    return Uint8List.fromList(frame.sublist(bodyOffset));
  }

  Future<Uint8List> synthesize(String text, {double rate = 1.0}) async {
    final normalized = normalizeTtsText(text);
    if (!hasSpeakableTtsText(normalized)) {
      return Uint8List(0);
    }
    final key = '$voice|$pitch|${rate.toStringAsFixed(2)}|$normalized';
    return _byteCache.getOrLoad(key, () async {
      final custom = _synthesizer;
      if (custom != null) {
        return custom(normalized, rate);
      }
      try {
        return await _synthesizeOnce(normalized, rate: rate, allowClockRetry: true);
      } on WebSocketException catch (error) {
        throw StateError('Edge 大声朗读连接被拒绝（可切换 HTTP / 本地模型）: ${error.message}');
      }
    });
  }

  @override
  Future<void> prefetch(String text, {double rate = 1.0}) async {
    try {
      await synthesize(text, rate: rate);
    } catch (_) {
      // Best-effort lookahead prefetch; playback surfaces errors if still broken.
    }
  }

  @override
  Future<void> configureAudioSession({
    required bool backgroundPlay,
    required bool allowSimultaneousPlay,
  }) async {
    _backgroundPlay = backgroundPlay;
    _allowSimultaneousPlay = allowSimultaneousPlay;
    await applyTtsAudioContext(
      _injectedPlayer ?? _ownedPlayer,
      backgroundPlay: backgroundPlay,
      allowSimultaneousPlay: allowSimultaneousPlay,
    );
  }

  HttpClient _ensureHttpClient() {
    return _sharedHttpClient ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = _userAgent;
  }

  Future<Uint8List> _synthesizeOnce(
    String text, {
    required double rate,
    required bool allowClockRetry,
  }) async {
    final requestId = _randomHex32();
    final gec = generateSecMsGec();
    final muid = _randomHex32(uppercase: true);
    final uri = Uri.parse(
      'https://speech.platform.bing.com/consumer/speech/synthesize/readaloud/edge/v1'
      '?TrustedClientToken=$trustedClientToken'
      '&ConnectionId=$requestId'
      '&Sec-MS-GEC=$gec'
      '&Sec-MS-GEC-Version=$secMsGecVersion',
    );

    final rng = math.Random.secure();
    final wsKey = base64Encode(List<int>.generate(16, (_) => rng.nextInt(256)));
    final client = _ensureHttpClient();
    WebSocket? ws;
    try {
      final req = await client.openUrl('GET', uri).timeout(
        const Duration(seconds: 12),
      );
      req.headers.set(HttpHeaders.connectionHeader, 'Upgrade');
      req.headers.set(HttpHeaders.upgradeHeader, 'websocket');
      req.headers.set('Sec-WebSocket-Version', '13');
      req.headers.set('Sec-WebSocket-Key', wsKey);
      req.headers.set(HttpHeaders.pragmaHeader, 'no-cache');
      req.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
      req.headers.set(
        'Origin',
        'chrome-extension://jdiccldimpdaibmpdkjnbmckianbfold',
      );
      req.headers.set(HttpHeaders.acceptLanguageHeader, 'en-US,en;q=0.9');
      req.headers.set(HttpHeaders.cookieHeader, 'muid=$muid;');

      final res = await req.close().timeout(const Duration(seconds: 12));
      if (res.statusCode != HttpStatus.switchingProtocols) {
        if (res.statusCode == HttpStatus.forbidden && allowClockRetry) {
          _calibrateClockSkewFromHeaders(res.headers);
          await res.drain<void>();
          return await _synthesizeOnce(text, rate: rate, allowClockRetry: false);
        }
        await res.drain<void>();
        throw WebSocketException(
          'HTTP status code: ${res.statusCode} ${res.reasonPhrase}',
        );
      }

      // Owned and closed by WebSocket.fromUpgradedSocket below.
      // ignore: close_sinks
      final socket = await res.detachSocket();
      ws = WebSocket.fromUpgradedSocket(socket, serverSide: false);

      final timestamp = _edgeTimestampString();
      ws.add(
        'X-Timestamp:$timestamp\r\n'
        'Content-Type:application/json; charset=utf-8\r\n'
        'Path:speech.config\r\n\r\n'
        '{"context":{"synthesis":{"audio":{"metadataoptions":'
        '{"sentenceBoundaryEnabled":"true","wordBoundaryEnabled":"false"},'
        '"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}\r\n',
      );

      final ssml = buildSsml(
        text: text,
        voice: voice,
        rate: rate,
        pitch: pitch,
      );
      ws.add(
        'X-RequestId:$requestId\r\n'
        'Content-Type:application/ssml+xml\r\n'
        'X-Timestamp:${timestamp}Z\r\n'
        'Path:ssml\r\n\r\n'
        '$ssml',
      );

      final audioBuilder = BytesBuilder(copy: false);
      final done = Completer<Uint8List>();
      late final StreamSubscription<dynamic> sub;
      sub = ws.listen(
        (event) {
          if (event is List<int>) {
            final chunk = extractAudioFromBinaryFrame(event);
            if (chunk.isNotEmpty) {
              audioBuilder.add(chunk);
            }
          } else if (event is String && event.contains('Path:turn.end')) {
            if (!done.isCompleted) {
              done.complete(audioBuilder.takeBytes());
            }
          }
        },
        onError: (Object error) {
          if (!done.isCompleted) {
            done.completeError(error);
          }
        },
        onDone: () {
          if (!done.isCompleted) {
            done.complete(audioBuilder.takeBytes());
          }
        },
      );

      try {
        final bytes = await done.future.timeout(const Duration(seconds: 20));
        if (bytes.isEmpty) {
          throw StateError('Edge 大声朗读返回空音频（可能被限流或风控）');
        }
        return bytes;
      } finally {
        await sub.cancel();
      }
    } finally {
      await ws?.close();
    }
  }

  AudioPlayer? _ensurePlayer() {
    if (_injectedPlayer != null) {
      return _injectedPlayer;
    }
    if (_ownedPlayer != null) {
      return _ownedPlayer;
    }
    AudioPlayer? created;
    runZonedGuarded(
      () {
        created = AudioPlayer();
        _ownedPlayer = created;
      },
      (_, _) {
        // Ignore GlobalAudioScope channel error in headless tests.
      },
    );
    return created;
  }

  @override
  Future<void> speak(String text, {double rate = 1.0}) async {
    final token = ++_speakToken;
    final normalized = normalizeTtsText(text);
    if (!hasSpeakableTtsText(normalized)) {
      scheduleMicrotask(() {
        if (token == _speakToken) {
          _onCompletion?.call();
        }
      });
      return;
    }
    final player = _ensurePlayer();
    if (player == null) {
      return;
    }
    try {
      _completeSub ??= player.onPlayerComplete.listen((_) {
        _onCompletion?.call();
      });
      await applyTtsAudioContext(
        player,
        backgroundPlay: _backgroundPlay,
        allowSimultaneousPlay: _allowSimultaneousPlay,
      );
      final bytes = await synthesize(normalized, rate: rate);
      if (token != _speakToken) {
        return;
      }
      if (bytes.isEmpty) {
        _onCompletion?.call();
        return;
      }
      await player.play(BytesSource(bytes, mimeType: 'audio/mpeg'));
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } on PlatformException catch (error) {
      if (token == _speakToken) {
        _onError?.call('Edge 音频播放失败: ${error.message ?? error.code}');
      }
    } catch (error) {
      if (token == _speakToken) {
        _onError?.call('$error');
      }
    }
  }

  @override
  Future<void> pause() async {
    _speakToken++;
    try {
      await _ownedPlayer?.pause();
      await _injectedPlayer?.pause();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    _speakToken++;
    try {
      await _ownedPlayer?.stop();
      await _injectedPlayer?.stop();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    _speakToken++;
    _byteCache.clear();
    _onCompletion = null;
    _onError = null;
    final client = _sharedHttpClient;
    _sharedHttpClient = null;
    client?.close(force: true);
    await _completeSub?.cancel();
    _completeSub = null;
    try {
      await _ownedPlayer?.dispose();
    } on MissingPluginException {
      // Ignore missing audio plugin in tests.
    } catch (_) {}
  }
}
