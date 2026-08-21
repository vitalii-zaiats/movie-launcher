/// Just enough protobuf to read and write two messages.
///
/// Hand-rolled rather than generated: between the broadcast header and the
/// status body there are nine fields worth reading, and a code generator plus
/// its runtime would be more machinery than the whole feature. Fields are
/// matched by the number on the wire, never by position, so a Steam update that
/// adds fields in the middle changes nothing here.
library;

import 'dart:typed_data';

/// One field as it sits on the wire.
class ProtoField {
  const ProtoField(this.number, this.wireType, this.value);

  final int number;
  final int wireType;

  /// `int` for varints and fixed numbers, `Uint8List` for length-delimited.
  final Object value;

  static const varint = 0;
  static const fixed64 = 1;
  static const delimited = 2;
  static const fixed32 = 5;

  int get asInt => value as int;

  bool get asBool => value != 0;

  Uint8List get asBytes => value as Uint8List;

  String get asString => String.fromCharCodes(asBytes);
}

/// Walks [bytes] field by field.
///
/// Returns what it managed to read rather than throwing on a truncated
/// message: this parses datagrams any host on the network can send, and a
/// malformed one should be ignored, not crash a launcher.
List<ProtoField> readMessage(Uint8List bytes) {
  final fields = <ProtoField>[];
  var at = 0;

  while (at < bytes.length) {
    final (tag, afterTag) = _varint(bytes, at);
    if (tag == null) break;

    final number = tag >> 3;
    final wireType = tag & 0x07;
    if (number == 0) break;

    switch (wireType) {
      case ProtoField.varint:
        final (value, next) = _varint(bytes, afterTag);
        if (value == null) return fields;
        fields.add(ProtoField(number, wireType, value));
        at = next;

      case ProtoField.fixed64:
        if (afterTag + 8 > bytes.length) return fields;
        fields.add(
          ProtoField(
            number,
            wireType,
            bytes.buffer.asByteData().getUint64(
              bytes.offsetInBytes + afterTag,
              Endian.little,
            ),
          ),
        );
        at = afterTag + 8;

      case ProtoField.fixed32:
        if (afterTag + 4 > bytes.length) return fields;
        fields.add(
          ProtoField(
            number,
            wireType,
            bytes.buffer.asByteData().getUint32(
              bytes.offsetInBytes + afterTag,
              Endian.little,
            ),
          ),
        );
        at = afterTag + 4;

      case ProtoField.delimited:
        final (length, afterLength) = _varint(bytes, afterTag);
        if (length == null || afterLength + length > bytes.length) {
          return fields;
        }
        fields.add(
          ProtoField(
            number,
            wireType,
            Uint8List.sublistView(bytes, afterLength, afterLength + length),
          ),
        );
        at = afterLength + length;

      default:
        // Groups (3 and 4) were removed from the language a decade ago and
        // nothing here emits them. Anything else is a corrupt datagram.
        return fields;
    }
  }

  return fields;
}

/// Builds a message out of fields, in the order given.
class ProtoWriter {
  final _bytes = BytesBuilder();

  Uint8List take() => _bytes.takeBytes();

  void varintField(int number, int value) {
    _varintOut((number << 3) | ProtoField.varint);
    _varintOut(value);
  }

  void bytesField(int number, List<int> value) {
    _varintOut((number << 3) | ProtoField.delimited);
    _varintOut(value.length);
    _bytes.add(value);
  }

  void _varintOut(int value) {
    var rest = value;
    while (true) {
      final byte = rest & 0x7f;
      rest = rest >>> 7;
      if (rest == 0) {
        _bytes.addByte(byte);
        return;
      }
      _bytes.addByte(byte | 0x80);
    }
  }
}

/// Reads a varint at [at]. `null` when the message runs out mid-number.
(int?, int) _varint(Uint8List bytes, int at) {
  var result = 0;
  var shift = 0;
  var index = at;

  while (index < bytes.length) {
    final byte = bytes[index++];
    result |= (byte & 0x7f) << shift;
    if (byte & 0x80 == 0) return (result, index);

    shift += 7;
    // Ten groups of seven bits is the most a 64-bit number can take; beyond
    // that the datagram is lying about its own shape.
    if (shift > 63) return (null, index);
  }

  return (null, index);
}
