import 'dart:async';
import 'dart:convert';

/// One server-sent event.
class SseMessage {
  const SseMessage({required this.event, required this.data, this.id});

  final String event;
  final String data;
  final String? id;
}

/// Splits a response body into server-sent events, by the rules of the
/// `text/event-stream` format: `\r\n`, `\n` or `\r` ends a line, a blank line
/// ends an event, `data` lines join with `\n`, and comments (the server's
/// `: ping`) are skipped. A multi-byte character split across chunks is put
/// back together, and an event cut off by the end of the body is dropped.
class SseDecoder extends StreamTransformerBase<List<int>, SseMessage> {
  const SseDecoder();

  @override
  Stream<SseMessage> bind(Stream<List<int>> stream) {
    return Stream.eventTransformed(
      stream
          .cast<List<int>>()
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter()),
      _SseSink.new,
    );
  }
}

class _SseSink implements EventSink<String> {
  _SseSink(this._out);

  final EventSink<SseMessage> _out;
  final _data = StringBuffer();
  var _hasData = false;
  var _event = '';
  String? _id;
  var _first = true;

  @override
  void add(String line) {
    if (_first) {
      _first = false;
      if (line.startsWith('\uFEFF')) line = line.substring(1);
    }
    if (line.isEmpty) {
      _dispatch();
      return;
    }
    if (line.startsWith(':')) return;
    final colon = line.indexOf(':');
    final field = colon < 0 ? line : line.substring(0, colon);
    var value = colon < 0 ? '' : line.substring(colon + 1);
    if (value.startsWith(' ')) value = value.substring(1);
    switch (field) {
      case 'data':
        if (_hasData) _data.write('\n');
        _data.write(value);
        _hasData = true;
      case 'event':
        _event = value;
      case 'id':
        if (!value.contains('\u0000')) _id = value;
    }
  }

  void _dispatch() {
    if (_hasData) {
      _out.add(
        SseMessage(
          event: _event.isEmpty ? 'message' : _event,
          data: _data.toString(),
          id: _id,
        ),
      );
    }
    _data.clear();
    _hasData = false;
    _event = '';
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) =>
      _out.addError(error, stackTrace);

  @override
  void close() => _out.close();
}
