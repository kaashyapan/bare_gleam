/// BARE encoder — converts BareValue trees into raw bytes.
///
/// Reference: https://baremessages.org  (draft-devault-bare-14)

import gleam/bit_array
import gleam/list

// ---------------------------------------------------------------------------
// Public API types
// ---------------------------------------------------------------------------

/// A dynamic BARE value.  Use the typed helpers below or build this tree
/// directly and pass it to `encode`.
pub type BareValue {
  BareUInt(Int)
  BareInt(Int)
  BareU8(Int)
  BareU16(Int)
  BareU32(Int)
  BareU64(Int)
  BareI8(Int)
  BareI16(Int)
  BareI32(Int)
  BareI64(Int)
  BareF32(Float)
  BareF64(Float)
  BareBool(Bool)
  BareStr(String)
  BareData(BitArray)
  BareVoid
  BareOptional(Result(BareValue, Nil))
  BareList(List(BareValue))
  BareMap(List(#(BareValue, BareValue)))
  BareUnion(Int, BareValue)   // tag, value
  BareStruct(List(#(String, BareValue)))  // ordered fields
}

// ---------------------------------------------------------------------------
// Encode
// ---------------------------------------------------------------------------

/// Encode a `BareValue` to a `BitArray` of bytes.
pub fn encode(value: BareValue) -> BitArray {
  case value {
    BareUInt(n)           -> encode_uint(n)
    BareInt(n)            -> encode_int(n)
    BareU8(n)             -> <<n:size(8)>>
    BareU16(n)            -> <<n:little-size(16)>>
    BareU32(n)            -> <<n:little-size(32)>>
    BareU64(n)            -> <<n:little-size(64)>>
    BareI8(n)             -> <<n:signed-size(8)>>
    BareI16(n)            -> <<n:signed-little-size(16)>>
    BareI32(n)            -> <<n:signed-little-size(32)>>
    BareI64(n)            -> <<n:signed-little-size(64)>>
    BareF32(f)            -> <<f:little-float-size(32)>>
    BareF64(f)            -> <<f:little-float-size(64)>>
    BareBool(True)        -> <<1:size(8)>>
    BareBool(False)       -> <<0:size(8)>>
    BareStr(s)            -> encode_str(s)
    BareData(b)           -> encode_data(b)
    BareVoid              -> <<>>
    BareOptional(value)   -> encode_optional(value)
    BareList(items)       -> encode_list(items)
    BareMap(pairs)        -> encode_map(pairs)
    BareUnion(tag, v)     -> bit_array.append(encode_uint(tag), encode(v))
    BareStruct(fields)    -> encode_struct(fields)
  }
}

// ---------------------------------------------------------------------------
// ULEB128 — unsigned LEB128 (used by uint, enum, list length, etc.)
// ---------------------------------------------------------------------------

/// Encode a non-negative integer as ULEB128.
pub fn encode_uint(n: Int) -> BitArray {
  do_encode_uint(n, <<>>)
}

fn do_encode_uint(n: Int, acc: BitArray) -> BitArray {
  let low7 = int_band(n, 0x7F)
  let rest = int_shr(n, 7)
  case rest {
    0 -> bit_array.append(acc, <<low7:size(8)>>)
    _ -> do_encode_uint(rest, bit_array.append(acc, <<int_bor(low7, 0x80):size(8)>>))
  }
}

// ---------------------------------------------------------------------------
// Zig-zag signed integer
// ---------------------------------------------------------------------------

/// Encode a signed integer using zig-zag then ULEB128.
pub fn encode_int(n: Int) -> BitArray {
  let zigzag = case n >= 0 {
    True  -> 2 * n
    False -> 2 * { -n } - 1
  }
  encode_uint(zigzag)
}

// ---------------------------------------------------------------------------
// String and data
// ---------------------------------------------------------------------------

fn encode_str(s: String) -> BitArray {
  let bytes = bit_array.from_string(s)
  let len   = bit_array.byte_size(bytes)
  bit_array.append(encode_uint(len), bytes)
}

fn encode_data(b: BitArray) -> BitArray {
  let len = bit_array.byte_size(b)
  bit_array.append(encode_uint(len), b)
}

// ---------------------------------------------------------------------------
// Aggregate helpers
// ---------------------------------------------------------------------------

fn encode_optional(v: Result(BareValue, Nil)) -> BitArray {
  case v {
    Error(Nil) -> <<0:size(8)>>
    Ok(inner) -> bit_array.append(<<1:size(8)>>, encode(inner))
  }
}

fn encode_list(items: List(BareValue)) -> BitArray {
  let len_bytes = encode_uint(list.length(items))
  list.fold(items, len_bytes, fn(acc, item) {
    bit_array.append(acc, encode(item))
  })
}

fn encode_map(pairs: List(#(BareValue, BareValue))) -> BitArray {
  let len_bytes = encode_uint(list.length(pairs))
  list.fold(pairs, len_bytes, fn(acc, pair) {
    let #(k, v) = pair
    acc
    |> bit_array.append(encode(k))
    |> bit_array.append(encode(v))
  })
}

fn encode_struct(fields: List(#(String, BareValue))) -> BitArray {
  list.fold(fields, <<>>, fn(acc, field) {
    let #(_, v) = field
    bit_array.append(acc, encode(v))
  })
}

// ---------------------------------------------------------------------------
// Bit-twiddling helpers (Gleam has no bitwise ops on Int in stdlib yet)
// ---------------------------------------------------------------------------

fn int_band(a: Int, b: Int) -> Int {
  // Use Erlang BIF via external call pattern
  do_band(a, b)
}

fn int_bor(a: Int, b: Int) -> Int {
  do_bor(a, b)
}

fn int_shr(a: Int, b: Int) -> Int {
  do_shr(a, b)
}

@external(erlang, "erlang", "band")
fn do_band(a: Int, b: Int) -> Int

@external(erlang, "erlang", "bor")
fn do_bor(a: Int, b: Int) -> Int

@external(erlang, "erlang", "bsr")
fn do_shr(a: Int, b: Int) -> Int
