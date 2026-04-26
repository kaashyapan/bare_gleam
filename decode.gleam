/// BARE decoder — reads raw bytes back into BareValue trees.
///
/// Each `decode_*` function takes a `BitArray` and returns
/// `Result(#(T, BitArray), String)` where the second element is
/// the unconsumed remainder.

import gleam/bit_array
import gleam/list
import gleam/result
import bare/encode.{type BareValue,
  BareUInt, BareInt, BareU8, BareU16, BareU32, BareU64,
  BareI8, BareI16, BareI32, BareI64, BareF32, BareF64,
  BareBool, BareStr, BareData, BareVoid,
  BareOptional, BareList, BareMap, BareUnion, BareStruct}

pub type DecodeError = String

pub type Decoder(a) = fn(BitArray) -> Result(#(a, BitArray), DecodeError)

// ---------------------------------------------------------------------------
// Unsigned ULEB128
// ---------------------------------------------------------------------------

pub fn decode_uint(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  do_decode_uint(buf, 0, 0)
}

fn do_decode_uint(
  buf: BitArray,
  acc: Int,
  shift: Int,
) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<byte:size(8), rest:bits>> -> {
      let low7 = do_band(byte, 0x7F)
      let acc2 = do_bor(acc, do_shl(low7, shift))
      case do_band(byte, 0x80) {
        0 -> Ok(#(acc2, rest))
        _ -> {
          case shift >= 63 {
            True  -> Error("uint overflow: too many ULEB128 bytes")
            False -> do_decode_uint(rest, acc2, shift + 7)
          }
        }
      }
    }
    _ -> Error("unexpected end of buffer decoding uint")
  }
}

// ---------------------------------------------------------------------------
// Signed zig-zag int
// ---------------------------------------------------------------------------

pub fn decode_int(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  use #(n, rest) <- result.try(decode_uint(buf))
  let value = case do_band(n, 1) {
    0 -> n / 2
    _ -> -{ n / 2 } - 1
  }
  Ok(#(value, rest))
}

// ---------------------------------------------------------------------------
// Fixed-width primitives
// ---------------------------------------------------------------------------

pub fn decode_u8(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:size(8), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding u8")
  }
}

pub fn decode_u16(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:little-size(16), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding u16")
  }
}

pub fn decode_u32(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:little-size(32), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding u32")
  }
}

pub fn decode_u64(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:little-size(64), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding u64")
  }
}

pub fn decode_i8(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:signed-size(8), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding i8")
  }
}

pub fn decode_i16(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:signed-little-size(16), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding i16")
  }
}

pub fn decode_i32(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:signed-little-size(32), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding i32")
  }
}

pub fn decode_i64(buf: BitArray) -> Result(#(Int, BitArray), DecodeError) {
  case buf {
    <<n:signed-little-size(64), rest:bits>> -> Ok(#(n, rest))
    _ -> Error("unexpected end of buffer decoding i64")
  }
}

pub fn decode_f32(buf: BitArray) -> Result(#(Float, BitArray), DecodeError) {
  case buf {
    <<f:little-float-size(32), rest:bits>> -> Ok(#(f, rest))
    _ -> Error("unexpected end of buffer decoding f32")
  }
}

pub fn decode_f64(buf: BitArray) -> Result(#(Float, BitArray), DecodeError) {
  case buf {
    <<f:little-float-size(64), rest:bits>> -> Ok(#(f, rest))
    _ -> Error("unexpected end of buffer decoding f64")
  }
}

pub fn decode_bool(buf: BitArray) -> Result(#(Bool, BitArray), DecodeError) {
  case buf {
    <<0:size(8), rest:bits>> -> Ok(#(False, rest))
    <<1:size(8), rest:bits>> -> Ok(#(True, rest))
    <<_:size(8), _:bits>>    -> Error("invalid bool byte (must be 0 or 1)")
    _ -> Error("unexpected end of buffer decoding bool")
  }
}

// ---------------------------------------------------------------------------
// String and data
// ---------------------------------------------------------------------------

pub fn decode_str(buf: BitArray) -> Result(#(String, BitArray), DecodeError) {
  use #(len, rest) <- result.try(decode_uint(buf))
  case rest {
    _ if bit_array.byte_size(rest) >= len -> {
      let bytes = bit_array.slice(rest, 0, len)
      let remainder = bit_array.slice(rest, len, bit_array.byte_size(rest) - len)
      case bytes, remainder {
        Ok(b), Ok(r) ->
          case bit_array.to_string(b) {
            Ok(s)    -> Ok(#(s, r))
            Error(_) -> Error("invalid UTF-8 in str")
          }
        _, _ -> Error("internal slice error decoding str")
      }
    }
    _ -> Error("buffer too short decoding str")
  }
}

pub fn decode_data(buf: BitArray) -> Result(#(BitArray, BitArray), DecodeError) {
  use #(len, rest) <- result.try(decode_uint(buf))
  case rest {
    _ if bit_array.byte_size(rest) >= len -> {
      case
        bit_array.slice(rest, 0, len),
        bit_array.slice(rest, len, bit_array.byte_size(rest) - len)
      {
        Ok(data), Ok(r) -> Ok(#(data, r))
        _, _ -> Error("internal slice error decoding data")
      }
    }
    _ -> Error("buffer too short decoding data")
  }
}

pub fn decode_fixed_data(
  len: Int,
) -> Decoder(BitArray) {
  fn(buf) {
    case bit_array.byte_size(buf) >= len {
      True ->
        case
          bit_array.slice(buf, 0, len),
          bit_array.slice(buf, len, bit_array.byte_size(buf) - len)
        {
          Ok(data), Ok(r) -> Ok(#(data, r))
          _, _ -> Error("internal slice error decoding data[n]")
        }
      False -> Error("buffer too short decoding fixed data")
    }
  }
}

// ---------------------------------------------------------------------------
// Aggregates
// ---------------------------------------------------------------------------

pub fn decode_optional(
  inner: Decoder(a),
) -> Decoder(Result(a, Nil)) {
  fn(buf) {
    case buf {
      <<0:size(8), rest:bits>> -> Ok(#(Error(Nil), rest))
      <<1:size(8), rest:bits>> -> {
        use #(v, r) <- result.try(inner(rest))
        Ok(#(Ok(v), r))
      }
      <<_:size(8), _:bits>> ->
        Error("invalid optional tag (must be 0 or 1)")
      _ -> Error("unexpected end of buffer decoding optional")
    }
  }
}

pub fn decode_list(inner: Decoder(a)) -> Decoder(List(a)) {
  fn(buf) {
    use #(count, rest) <- result.try(decode_uint(buf))
    decode_n_items(inner, count, rest, [])
  }
}

pub fn decode_fixed_list(inner: Decoder(a), count: Int) -> Decoder(List(a)) {
  fn(buf) { decode_n_items(inner, count, buf, []) }
}

fn decode_n_items(
  inner: Decoder(a),
  remaining: Int,
  buf: BitArray,
  acc: List(a),
) -> Result(#(List(a), BitArray), DecodeError) {
  case remaining {
    0 -> Ok(#(list.reverse(acc), buf))
    n -> {
      use #(v, rest) <- result.try(inner(buf))
      decode_n_items(inner, n - 1, rest, [v, ..acc])
    }
  }
}

pub fn decode_map(
  key_dec: Decoder(k),
  val_dec: Decoder(v),
) -> Decoder(List(#(k, v))) {
  fn(buf) {
    use #(count, rest) <- result.try(decode_uint(buf))
    decode_n_pairs(key_dec, val_dec, count, rest, [])
  }
}

fn decode_n_pairs(
  kd: Decoder(k),
  vd: Decoder(v),
  remaining: Int,
  buf: BitArray,
  acc: List(#(k, v)),
) -> Result(#(List(#(k, v)), BitArray), DecodeError) {
  case remaining {
    0 -> Ok(#(list.reverse(acc), buf))
    n -> {
      use #(k, r1) <- result.try(kd(buf))
      use #(v, r2) <- result.try(vd(r1))
      decode_n_pairs(kd, vd, n - 1, r2, [#(k, v), ..acc])
    }
  }
}

/// Decode a union given a list of `#(tag, decoder)` pairs.
pub fn decode_union(
  members: List(#(Int, Decoder(a))),
) -> Decoder(#(Int, a)) {
  fn(buf) {
    use #(tag, rest) <- result.try(decode_uint(buf))
    case list.find(members, fn(m) { m.0 == tag }) {
      Ok(#(_, dec)) -> {
        use #(v, r) <- result.try(dec(rest))
        Ok(#(#(tag, v), r))
      }
      Error(_) -> Error("unknown union tag: " <> int_to_string(tag))
    }
  }
}

// ---------------------------------------------------------------------------
// BareValue dynamic decoder (reads the tag-free encoding given a schema hint)
// You normally use the typed decoders above; this is for completeness.
// ---------------------------------------------------------------------------

/// Decode a full `BareValue` given its type tag (for dynamic dispatch).
pub type TypeHint {
  HUInt
  HInt
  HU8 HU16 HU32 HU64
  HI8 HI16 HI32 HI64
  HF32 HF64
  HBool
  HStr
  HData
  HVoid
  HOptional(TypeHint)
  HList(TypeHint)
  HMap(TypeHint, TypeHint)
  HUnion(List(#(Int, TypeHint)))
  HStruct(List(#(String, TypeHint)))
}

pub fn decode_value(
  hint: TypeHint,
  buf: BitArray,
) -> Result(#(BareValue, BitArray), DecodeError) {
  case hint {
    HUInt  -> result.map(decode_uint(buf), fn(p) { #(BareUInt(p.0),  p.1) })
    HInt   -> result.map(decode_int(buf),  fn(p) { #(BareInt(p.0),   p.1) })
    HU8    -> result.map(decode_u8(buf),   fn(p) { #(BareU8(p.0),    p.1) })
    HU16   -> result.map(decode_u16(buf),  fn(p) { #(BareU16(p.0),   p.1) })
    HU32   -> result.map(decode_u32(buf),  fn(p) { #(BareU32(p.0),   p.1) })
    HU64   -> result.map(decode_u64(buf),  fn(p) { #(BareU64(p.0),   p.1) })
    HI8    -> result.map(decode_i8(buf),   fn(p) { #(BareI8(p.0),    p.1) })
    HI16   -> result.map(decode_i16(buf),  fn(p) { #(BareI16(p.0),   p.1) })
    HI32   -> result.map(decode_i32(buf),  fn(p) { #(BareI32(p.0),   p.1) })
    HI64   -> result.map(decode_i64(buf),  fn(p) { #(BareI64(p.0),   p.1) })
    HF32   -> result.map(decode_f32(buf),  fn(p) { #(BareF32(p.0),   p.1) })
    HF64   -> result.map(decode_f64(buf),  fn(p) { #(BareF64(p.0),   p.1) })
    HBool  -> result.map(decode_bool(buf), fn(p) { #(BareBool(p.0),  p.1) })
    HStr   -> result.map(decode_str(buf),  fn(p) { #(BareStr(p.0),   p.1) })
    HData  -> result.map(decode_data(buf), fn(p) { #(BareData(p.0),  p.1) })
    HVoid  -> Ok(#(BareVoid, buf))

    HOptional(inner) ->
      decode_optional_value(inner, buf)

    HList(inner) ->
      decode_list_value(inner, buf)

    HMap(kh, vh) ->
      decode_map_value(kh, vh, buf)

    HUnion(members) ->
      decode_union_value(members, buf)

    HStruct(fields) ->
      decode_struct_value(fields, buf)
  }
}

fn decode_optional_value(
  inner: TypeHint,
  buf: BitArray,
) -> Result(#(BareValue, BitArray), DecodeError) {
  case buf {
    <<0:size(8), rest:bits>> ->
      Ok(#(BareOptional(Error(Nil)), rest))
    <<1:size(8), rest:bits>> -> {
      use #(v, r) <- result.try(decode_value(inner, rest))
      Ok(#(BareOptional(Ok(v)), r))
    }
    <<_:size(8), _:bits>> ->
      Error("invalid optional tag")
    _ -> Error("unexpected end of buffer decoding optional")
  }
}

fn decode_list_value(
  inner: TypeHint,
  buf: BitArray,
) -> Result(#(BareValue, BitArray), DecodeError) {
  use #(count, rest) <- result.try(decode_uint(buf))
  use #(items, r) <- result.try(decode_n_value_items(inner, count, rest, []))
  Ok(#(BareList(items), r))
}

fn decode_n_value_items(
  hint: TypeHint,
  remaining: Int,
  buf: BitArray,
  acc: List(BareValue),
) -> Result(#(List(BareValue), BitArray), DecodeError) {
  case remaining {
    0 -> Ok(#(list.reverse(acc), buf))
    n -> {
      use #(v, rest) <- result.try(decode_value(hint, buf))
      decode_n_value_items(hint, n - 1, rest, [v, ..acc])
    }
  }
}

fn decode_map_value(
  kh: TypeHint,
  vh: TypeHint,
  buf: BitArray,
) -> Result(#(BareValue, BitArray), DecodeError) {
  use #(count, rest) <- result.try(decode_uint(buf))
  use #(pairs, r) <- result.try(decode_n_value_pairs(kh, vh, count, rest, []))
  Ok(#(BareMap(pairs), r))
}

fn decode_n_value_pairs(
  kh: TypeHint,
  vh: TypeHint,
  remaining: Int,
  buf: BitArray,
  acc: List(#(BareValue, BareValue)),
) -> Result(#(List(#(BareValue, BareValue)), BitArray), DecodeError) {
  case remaining {
    0 -> Ok(#(list.reverse(acc), buf))
    n -> {
      use #(k, r1) <- result.try(decode_value(kh, buf))
      use #(v, r2) <- result.try(decode_value(vh, r1))
      decode_n_value_pairs(kh, vh, n - 1, r2, [#(k, v), ..acc])
    }
  }
}

fn decode_union_value(
  members: List(#(Int, TypeHint)),
  buf: BitArray,
) -> Result(#(BareValue, BitArray), DecodeError) {
  use #(tag, rest) <- result.try(decode_uint(buf))
  case list.find(members, fn(m) { m.0 == tag }) {
    Ok(#(_, hint)) -> {
      use #(v, r) <- result.try(decode_value(hint, rest))
      Ok(#(BareUnion(tag, v), r))
    }
    Error(_) -> Error("unknown union tag: " <> int_to_string(tag))
  }
}

fn decode_struct_value(
  fields: List(#(String, TypeHint)),
  buf: BitArray,
) -> Result(#(BareValue, BitArray), DecodeError) {
  decode_struct_fields(fields, buf, [])
}

fn decode_struct_fields(
  remaining: List(#(String, TypeHint)),
  buf: BitArray,
  acc: List(#(String, BareValue)),
) -> Result(#(BareValue, BitArray), DecodeError) {
  case remaining {
    [] -> Ok(#(BareStruct(list.reverse(acc)), buf))
    [#(name, hint), ..rest] -> {
      use #(v, r) <- result.try(decode_value(hint, buf))
      decode_struct_fields(rest, r, [#(name, v), ..acc])
    }
  }
}

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

@external(erlang, "erlang", "band")
fn do_band(a: Int, b: Int) -> Int

@external(erlang, "erlang", "bor")
fn do_bor(a: Int, b: Int) -> Int

@external(erlang, "erlang", "bsl")
fn do_shl(a: Int, b: Int) -> Int

@external(erlang, "erlang", "integer_to_list")
fn erl_int_to_charlist(n: Int) -> List(Int)

fn int_to_string(n: Int) -> String {
  // Simple conversion via bit_array
  case bit_array.to_string(<<n:utf8>>) {
    Ok(s) -> s
    Error(_) -> do_int_to_string(n)
  }
}

@external(erlang, "erlang", "integer_to_binary")
fn do_int_to_string(n: Int) -> String
