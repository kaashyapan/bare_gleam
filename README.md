# bare_gleam

A pure-Gleam implementation of the **BARE** (Binary Application Record Encoding)
serialisation format, as specified in
[draft-devault-bare-14](https://www.ietf.org/archive/id/draft-devault-bare-14.txt).

## Project structure

```
bare_gleam/
├── gleam.toml
├── src/
│   ├── bare/
│   │   ├── encode.gleam   ← BareValue type + encoder
│   │   └── decode.gleam   ← TypeHint type + decoder
│   └── bare_gleam.gleam   ← Demo main + stringifier
└── test/
    └── bare_gleam_test.gleam  ← Unit tests (gleeunit)
```

## Quick start

```sh
cd bare_gleam
gleam run    # runs main() — encodes and decodes example values
gleam test   # runs unit tests
```

## Type system

Every BARE type maps to a `BareValue` variant for encoding and a `TypeHint`
variant for decoding:

| BARE type          | `BareValue`              | `TypeHint`                   |
|--------------------|--------------------------|------------------------------|
| `uint`             | `BareUInt(Int)`          | `HUInt`                      |
| `int`              | `BareInt(Int)`           | `HInt`                       |
| `u8..u64`          | `BareU8(Int)` …          | `HU8` …                      |
| `i8..i64`          | `BareI8(Int)` …          | `HI8` …                      |
| `f32` / `f64`      | `BareF32(Float)` …       | `HF32` / `HF64`              |
| `bool`             | `BareBool(Bool)`         | `HBool`                      |
| `str`              | `BareStr(String)`        | `HStr`                       |
| `data`             | `BareData(BitArray)`     | `HData`                      |
| `void`             | `BareVoid`               | `HVoid`                      |
| `optional<T>`      | `BareOptional(Result(BareValue, Nil))` | `HOptional(TypeHint)` |
| `list<T>`          | `BareList(List(BareValue))` | `HList(TypeHint)`         |
| `map<K><V>`        | `BareMap(List(#(BareValue, BareValue)))` | `HMap(TypeHint, TypeHint)` |
| `union {…}`        | `BareUnion(Int, BareValue)` | `HUnion(List(#(Int, TypeHint)))` |
| `struct {…}`       | `BareStruct(List(#(String, BareValue)))` | `HStruct(List(#(String, TypeHint)))` |

## Encoding

```gleam
import bare/encode.{BareStr, BareUInt, BareStruct, BareList, encode}

let msg = BareStruct([
  #("name",  BareStr("Alice")),
  #("score", BareUInt(42)),
])

let bytes = encode(msg)  // BitArray
```

## Decoding

```gleam
import bare/decode.{HStruct, HStr, HUInt, decode_value}

let hint = HStruct([#("name", HStr), #("score", HUInt)])

case decode_value(hint, bytes) {
  Ok(#(value, _rest)) -> // use value
  Error(msg)          -> // handle error
}
```

## Typed decoders

For performance-critical paths you can use the monomorphic decoders directly:

```gleam
import bare/decode.{decode_uint, decode_str, decode_bool,
                    decode_optional, decode_list, decode_map, decode_union}

// All have signature:  fn(BitArray) -> Result(#(T, BitArray), String)
let Ok(#(n, rest)) = decode_uint(buf)
let Ok(#(s, rest)) = decode_str(rest)
```

## Versioned messages (Appendix B pattern)

```gleam
// Schema:
//   type MessageV1 struct { … }
//   type MessageV2 struct { … }
//   type Message   union  { MessageV1 | MessageV2 }

let hint = HUnion([
  #(0, message_v1_hint()),
  #(1, message_v2_hint()),
])

case decode_value(hint, bytes) {
  Ok(#(BareUnion(0, v1), _)) -> handle_v1(v1)
  Ok(#(BareUnion(1, v2), _)) -> handle_v2(v2)
  Error(e)                   -> panic as e
  _ -> panic as "unreachable"
}
```

## Wire format highlights

- **uint / int**: ULEB128 and zig-zag-then-ULEB128 respectively — compact
  variable-length encoding.
- **Fixed integers**: little-endian two's complement.
- **str / data**: uint-prefixed length followed by raw bytes.
- **optional**: single `0x00` byte for absent, `0x01 <value>` for present.
- **list**: uint count followed by concatenated items.
- **map**: uint count followed by interleaved key/value pairs.
- **union**: uint tag followed by the encoded value.
- **struct**: fields concatenated in declaration order — no field names on wire.
- **void**: zero bytes.
