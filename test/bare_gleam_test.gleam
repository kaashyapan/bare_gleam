import bare/decode.{
  HBool, HData, HF32, HF64, HI16, HI32, HI64, HI8, HInt, HList, HMap, HOptional,
  HStr, HStruct, HU16, HU32, HU64, HU8, HUInt, HUnion, HVoid, decode_bool,
  decode_int, decode_str, decode_uint, decode_value,
}
import bare/encode.{
  BareBool, BareData, BareF32, BareF64, BareI16, BareI32, BareI64, BareI8,
  BareInt, BareList, BareMap, BareOptional, BareStr, BareStruct, BareU16,
  BareU32, BareU64, BareU8, BareUInt, BareUnion, BareVoid, encode, encode_int,
  encode_uint,
}
import gleam/bit_array
import gleam/list
import gleeunit
import gleeunit/should

pub fn main() {
  gleeunit.main()
}

// ---------------------------------------------------------------------------
// ULEB128 uint
// ---------------------------------------------------------------------------

pub fn uint_zero_test() {
  encode_uint(0) |> should.equal(<<0x00>>)
}

pub fn uint_127_test() {
  encode_uint(127) |> should.equal(<<0x7f>>)
}

pub fn uint_128_test() {
  // 128 = 0x80 -> two-byte ULEB128: 0x80 0x01
  encode_uint(128) |> should.equal(<<0x80, 0x01>>)
}

pub fn uint_300_test() {
  // 300 = 0x12C  -> ULEB128: (0x2C | 0x80) = 0xAC, then 0x02
  encode_uint(300) |> should.equal(<<0xAC, 0x02>>)
}

pub fn uint_roundtrip_test() {
  let values = [0, 1, 63, 64, 127, 128, 255, 256, 16_383, 16_384, 2_097_151]
  list.each(values, fn(n) {
    let enc = encode_uint(n)
    case decode_uint(enc) {
      Ok(#(decoded, <<>>)) -> decoded |> should.equal(n)
      _ -> should.fail()
    }
  })
}

// ---------------------------------------------------------------------------
// Zig-zag signed int (Appendix A values)
// ---------------------------------------------------------------------------

pub fn int_zero_test() {
  encode_int(0) |> should.equal(<<0x00>>)
}

pub fn int_pos1_test() {
  encode_int(1) |> should.equal(<<0x02>>)
}

pub fn int_neg1_test() {
  encode_int(-1) |> should.equal(<<0x01>>)
}

pub fn int_neg255_test() {
  encode_int(-255) |> should.equal(<<0xFD, 0x03>>)
}

pub fn int_roundtrip_test() {
  let values = [0, 1, -1, 63, -63, 64, -64, 255, -255, 1000, -1000]
  list.each(values, fn(n) {
    let enc = encode_int(n)
    case decode_int(enc) {
      Ok(#(decoded, <<>>)) -> decoded |> should.equal(n)
      _ -> should.fail()
    }
  })
}

// ---------------------------------------------------------------------------
// Bool
// ---------------------------------------------------------------------------

pub fn bool_true_test() {
  encode(BareBool(True)) |> should.equal(<<0x01>>)
}

pub fn bool_false_test() {
  encode(BareBool(False)) |> should.equal(<<0x00>>)
}

pub fn bool_roundtrip_test() {
  let enc_t = encode(BareBool(True))
  case decode_value(HBool, enc_t) {
    Ok(#(BareBool(True), <<>>)) -> should.equal(True, True)
    _ -> should.fail()
  }
}

pub fn bool_invalid_test() {
  case decode_bool(<<0x02>>) {
    Error(_) -> should.equal(True, True)
    Ok(_) -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// String — Appendix A: "BARE" = 04 42 41 52 45
// ---------------------------------------------------------------------------

pub fn str_bare_test() {
  encode(BareStr("BARE")) |> should.equal(<<0x04, 0x42, 0x41, 0x52, 0x45>>)
}

pub fn str_roundtrip_test() {
  let strings = ["", "hello", "BARE", "UTF-8: café", "日本語"]
  list.each(strings, fn(s) {
    let enc = encode(BareStr(s))
    case decode_value(HStr, enc) {
      Ok(#(BareStr(decoded), <<>>)) -> decoded |> should.equal(s)
      _ -> should.fail()
    }
  })
}

// ---------------------------------------------------------------------------
// Fixed-width integers
// ---------------------------------------------------------------------------

pub fn u32_zero_test() {
  encode(BareU32(0)) |> should.equal(<<0x00, 0x00, 0x00, 0x00>>)
}

pub fn u32_one_test() {
  encode(BareU32(1)) |> should.equal(<<0x01, 0x00, 0x00, 0x00>>)
}

pub fn u32_255_test() {
  encode(BareU32(255)) |> should.equal(<<0xFF, 0x00, 0x00, 0x00>>)
}

pub fn i16_neg1_test() {
  encode(BareI16(-1)) |> should.equal(<<0xFF, 0xFF>>)
}

pub fn i16_neg255_test() {
  encode(BareI16(-255)) |> should.equal(<<0x01, 0xFF>>)
}

// ---------------------------------------------------------------------------
// Optional
// ---------------------------------------------------------------------------

pub fn optional_unset_test() {
  encode(BareOptional(Error(Nil))) |> should.equal(<<0x00>>)
}

pub fn optional_set_test() {
  encode(BareOptional(Ok(BareU32(1))))
  |> should.equal(<<0x01, 0x01, 0x00, 0x00, 0x00>>)
}

pub fn optional_roundtrip_test() {
  let v = BareOptional(Ok(BareStr("hello")))
  let enc = encode(v)
  case decode_value(HOptional(HStr), enc) {
    Ok(#(BareOptional(Ok(BareStr("hello"))), <<>>)) -> should.equal(True, True)
    _ -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// List
// ---------------------------------------------------------------------------

pub fn list_roundtrip_test() {
  let v = BareList([BareStr("foo"), BareStr("bar"), BareStr("buzz")])
  let enc = encode(v)
  case decode_value(HList(HStr), enc) {
    Ok(#(BareList([BareStr("foo"), BareStr("bar"), BareStr("buzz")]), <<>>)) ->
      should.equal(True, True)
    _ -> should.fail()
  }
}

pub fn list_empty_test() {
  let v = BareList([])
  let enc = encode(v)
  case decode_value(HList(HUInt), enc) {
    Ok(#(BareList([]), <<>>)) -> should.equal(True, True)
    _ -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// Map
// ---------------------------------------------------------------------------

pub fn map_roundtrip_test() {
  let v =
    BareMap([
      #(BareStr("key1"), BareU32(1)),
      #(BareStr("key2"), BareU32(2)),
    ])
  let enc = encode(v)
  case decode_value(HMap(HStr, HU32), enc) {
    Ok(#(BareMap(pairs), <<>>)) -> list.length(pairs) |> should.equal(2)
    _ -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// Struct
// ---------------------------------------------------------------------------

pub fn struct_roundtrip_test() {
  // From Appendix A: struct{foo:uint=255, bar:int=-255, buzz:str="BARE"}
  // Expected: FF 01 FD 03 04 42 41 52 45
  let v =
    BareStruct([
      #("foo", BareUInt(255)),
      #("bar", BareInt(-255)),
      #("buzz", BareStr("BARE")),
    ])
  let enc = encode(v)
  enc |> should.equal(<<0xFF, 0x01, 0xFD, 0x03, 0x04, 0x42, 0x41, 0x52, 0x45>>)

  let hint = HStruct([#("foo", HUInt), #("bar", HInt), #("buzz", HStr)])
  case decode_value(hint, enc) {
    Ok(#(BareStruct(fields), <<>>)) -> list.length(fields) |> should.equal(3)
    _ -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// Union
// ---------------------------------------------------------------------------

pub fn union_roundtrip_test() {
  let v = BareUnion(2, BareStr("hello"))
  let enc = encode(v)
  let hint =
    HUnion([
      #(0, HUInt),
      #(1, HBool),
      #(2, HStr),
    ])
  case decode_value(hint, enc) {
    Ok(#(BareUnion(2, BareStr("hello")), <<>>)) -> should.equal(True, True)
    _ -> should.fail()
  }
}

pub fn union_void_test() {
  // TerminatedEmployee = union tag 2, void value -> single byte 0x02
  let v = BareUnion(2, BareVoid)
  encode(v) |> should.equal(<<0x02>>)
}

pub fn union_unknown_tag_test() {
  let hint = HUnion([#(0, HUInt), #(1, HStr)])
  case decode_value(hint, <<0x05, 0x00>>) {
    Error(_) -> should.equal(True, True)
    Ok(_) -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// Data
// ---------------------------------------------------------------------------

pub fn data_roundtrip_test() {
  let bytes = <<0xAA, 0xBB, 0xCC, 0xDD>>
  let v = BareData(bytes)
  let enc = encode(v)
  case decode_value(HData, enc) {
    Ok(#(BareData(decoded), <<>>)) -> decoded |> should.equal(bytes)
    _ -> should.fail()
  }
}

// ---------------------------------------------------------------------------
// Void
// ---------------------------------------------------------------------------

pub fn void_encodes_to_nothing_test() {
  encode(BareVoid) |> should.equal(<<>>)
}

// ---------------------------------------------------------------------------
// Leftover bytes
// ---------------------------------------------------------------------------

pub fn decode_leaves_remainder_test() {
  // Encoding two uints back-to-back; decode_uint should only consume the first.
  let buf = bit_array.append(encode_uint(42), encode_uint(99))
  case decode_uint(buf) {
    Ok(#(42, rest)) ->
      case decode_uint(rest) {
        Ok(#(99, <<>>)) -> should.equal(True, True)
        _ -> should.fail()
      }
    _ -> should.fail()
  }
}
