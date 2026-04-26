/// bare_gleam — main module
///
/// Demonstrates BARE encoding and decoding with the example schema from
/// Appendix B of draft-devault-bare-14:
///
///   type Department enum { ACCOUNTING ADMINISTRATION CUSTOMER_SERVICE DEVELOPMENT JSMITH=99 }
///   type Address    list<str>[4]
///   type Customer   struct { name email address orders metadata }
///   type Employee   struct { name email address department hireDate publicKey metadata }
///   type Person     union  { Customer | Employee | TerminatedEmployee }

import gleam/io
import gleam/bit_array
import gleam/list
import bare/encode.{
  type BareValue,
  BareUInt, BareInt, BareU8, BareU16, BareU32, BareU64,
  BareI8, BareI16, BareI32, BareI64, BareF32, BareF64,
  BareBool, BareStr, BareData, BareVoid,
  BareOptional, BareList, BareMap, BareUnion, BareStruct,
  encode,
}
import bare/decode.{
  type TypeHint,
  HUInt, HInt, HU8, HU16, HU32, HU64,
  HI8, HI16, HI32, HI64, HF32, HF64,
  HBool, HStr, HData, HVoid,
  HOptional, HList, HMap, HUnion, HStruct,
  decode_value,
}

// ---------------------------------------------------------------------------
// Schema definitions (type hints for the decoder)
// ---------------------------------------------------------------------------

/// Department enum values
pub const dept_accounting        = 0
pub const dept_administration    = 1
pub const dept_customer_service  = 2
pub const dept_development       = 3
pub const dept_jsmith            = 99

/// Person union tags
pub const tag_customer            = 0
pub const tag_employee            = 1
pub const tag_terminated          = 2

// Type hints mirror the schema
fn address_hint() -> TypeHint {
  // list<str>[4] — fixed list of 4 strings
  HList(HStr)  // we use variable list here for simplicity; adjust for strict fixed-list
}

fn orders_hint() -> TypeHint {
  HList(HStruct([
    #("orderId",  HI64),
    #("quantity", HI32),
  ]))
}

fn customer_hint() -> TypeHint {
  HStruct([
    #("name",     HStr),
    #("email",    HStr),
    #("address",  address_hint()),
    #("orders",   orders_hint()),
    #("metadata", HMap(HStr, HData)),
  ])
}

fn employee_hint() -> TypeHint {
  HStruct([
    #("name",       HStr),
    #("email",      HStr),
    #("address",    address_hint()),
    #("department", HUInt),
    #("hireDate",   HStr),
    #("publicKey",  HOptional(HData)),
    #("metadata",   HMap(HStr, HData)),
  ])
}

fn person_hint() -> TypeHint {
  HUnion([
    #(tag_customer,   customer_hint()),
    #(tag_employee,   employee_hint()),
    #(tag_terminated, HVoid),
  ])
}

// ---------------------------------------------------------------------------
// Building example values
// ---------------------------------------------------------------------------

fn make_customer() -> BareValue {
  BareUnion(tag_customer, BareStruct([
    #("name",  BareStr("James Smith")),
    #("email", BareStr("jsmith@example.org")),
    #("address", BareList([
      BareStr("123 Main St"),
      BareStr("Philadelphia"),
      BareStr("PA"),
      BareStr("United States"),
    ])),
    #("orders", BareList([
      BareStruct([
        #("orderId",  BareI64(4_242_424_242)),
        #("quantity", BareI32(5)),
      ]),
    ])),
    #("metadata", BareMap([])),
  ]))
}

fn make_employee() -> BareValue {
  BareUnion(tag_employee, BareStruct([
    #("name",       BareStr("Tiffany Doe")),
    #("email",      BareStr("tiffanyd@acme.corp")),
    #("address", BareList([
      BareStr("123 Main St"),
      BareStr("Philadelphia"),
      BareStr("PA"),
      BareStr("United States"),
    ])),
    #("department", BareUInt(dept_administration)),
    #("hireDate",   BareStr("2020-06-21T21:18:05Z")),
    #("publicKey",  BareOptional(Error(Nil))),
    #("metadata",   BareMap([])),
  ]))
}

fn make_terminated() -> BareValue {
  BareUnion(tag_terminated, BareVoid)
}

// ---------------------------------------------------------------------------
// Pretty-print helpers
// ---------------------------------------------------------------------------

fn hex_of(b: BitArray) -> String {
  b
  |> bit_array.to_string
  |> fn(r) {
    case r {
      Ok(s) -> s  // If it's printable ASCII, show as text
      Error(_) -> "<binary>"
    }
  }
}

fn print_hex(label: String, b: BitArray) -> Nil {
  io.println(label <> " (" <> int_to_str(bit_array.byte_size(b)) <> " bytes): ")
  io.println("  " <> format_hex(b))
}

fn format_hex(b: BitArray) -> String {
  case b {
    <<>> -> ""
    <<byte:size(8), rest:bits>> ->
      byte_to_hex(byte) <> " " <> format_hex(rest)
    _ -> ""
  }
}

fn byte_to_hex(n: Int) -> String {
  let hi = n / 16
  let lo = n - hi * 16
  nibble(hi) <> nibble(lo)
}

fn nibble(n: Int) -> String {
  case n {
    0 -> "0"  1 -> "1"  2 -> "2"  3 -> "3"
    4 -> "4"  5 -> "5"  6 -> "6"  7 -> "7"
    8 -> "8"  9 -> "9"  10 -> "a" 11 -> "b"
    12 -> "c" 13 -> "d" 14 -> "e" _ -> "f"
  }
}

@external(erlang, "erlang", "integer_to_binary")
fn int_to_str(n: Int) -> String

// ---------------------------------------------------------------------------
// Main
// ---------------------------------------------------------------------------

pub fn main() {
  io.println("=== BARE Encoding / Decoding Demo ===\n")

  // --- Primitives ---
  io.println("── Primitives ──────────────────────")

  let uint_val = BareUInt(300)
  let uint_enc = encode(uint_val)
  print_hex("uint(300)", uint_enc)
  case decode_value(HUInt, uint_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  let int_neg = BareInt(-255)
  let int_enc = encode(int_neg)
  print_hex("int(-255)", int_enc)
  case decode_value(HInt, int_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  let str_val = BareStr("BARE")
  let str_enc = encode(str_val)
  print_hex("str(\"BARE\")", str_enc)
  case decode_value(HStr, str_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  let bool_val = BareBool(True)
  let bool_enc = encode(bool_val)
  print_hex("bool(true)", bool_enc)
  case decode_value(HBool, bool_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  io.println("")

  // --- Optional ---
  io.println("── Optional ────────────────────────")
  let opt_set   = BareOptional(Ok(BareU32(42)))
  let opt_unset = BareOptional(Error(Nil))
  let opt_set_enc   = encode(opt_set)
  let opt_unset_enc = encode(opt_unset)
  print_hex("optional<u32>(42)", opt_set_enc)
  case decode_value(HOptional(HU32), opt_set_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }
  print_hex("optional<u32>(unset)", opt_unset_enc)
  case decode_value(HOptional(HU32), opt_unset_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }
  io.println("")

  // --- List ---
  io.println("── List ────────────────────────────")
  let list_val = BareList([BareStr("foo"), BareStr("bar"), BareStr("buzz")])
  let list_enc = encode(list_val)
  print_hex("list<str>([foo,bar,buzz])", list_enc)
  case decode_value(HList(HStr), list_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }
  io.println("")

  // --- Struct ---
  io.println("── Struct ──────────────────────────")
  let struct_val = BareStruct([
    #("foo",  BareUInt(255)),
    #("bar",  BareInt(-255)),
    #("buzz", BareStr("BARE")),
  ])
  let struct_enc = encode(struct_val)
  print_hex("struct{foo:uint,bar:int,buzz:str}", struct_enc)
  let struct_hint = HStruct([#("foo", HUInt), #("bar", HInt), #("buzz", HStr)])
  case decode_value(struct_hint, struct_enc) {
    Ok(#(v, _)) -> io.println("  decoded: " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }
  io.println("")

  // --- Person union (Appendix B examples) ---
  io.println("── Person Union (Appendix B) ───────")

  let customer = make_customer()
  let cust_enc = encode(customer)
  print_hex("Customer (Person tag=0)", cust_enc)
  case decode_value(person_hint(), cust_enc) {
    Ok(#(BareUnion(0, _), _)) -> io.println("  decoded: Customer ✓")
    Ok(#(v, _)) -> io.println("  decoded (unexpected): " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  let employee = make_employee()
  let emp_enc = encode(employee)
  print_hex("Employee (Person tag=1)", emp_enc)
  case decode_value(person_hint(), emp_enc) {
    Ok(#(BareUnion(1, _), _)) -> io.println("  decoded: Employee ✓")
    Ok(#(v, _)) -> io.println("  decoded (unexpected): " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  let terminated = make_terminated()
  let term_enc = encode(terminated)
  print_hex("TerminatedEmployee (Person tag=2)", term_enc)
  case decode_value(person_hint(), term_enc) {
    Ok(#(BareUnion(2, BareVoid), _)) -> io.println("  decoded: TerminatedEmployee ✓")
    Ok(#(v, _)) -> io.println("  decoded (unexpected): " <> bare_value_to_string(v))
    Error(e)    -> io.println("  ERROR: " <> e)
  }

  io.println("\n=== Done ===")
}

// ---------------------------------------------------------------------------
// Debug stringifier for BareValue
// ---------------------------------------------------------------------------

pub fn bare_value_to_string(v: BareValue) -> String {
  case v {
    BareUInt(n)  -> "uint(" <> int_to_str(n) <> ")"
    BareInt(n)   -> "int(" <> int_to_str(n) <> ")"
    BareU8(n)    -> "u8(" <> int_to_str(n) <> ")"
    BareU16(n)   -> "u16(" <> int_to_str(n) <> ")"
    BareU32(n)   -> "u32(" <> int_to_str(n) <> ")"
    BareU64(n)   -> "u64(" <> int_to_str(n) <> ")"
    BareI8(n)    -> "i8(" <> int_to_str(n) <> ")"
    BareI16(n)   -> "i16(" <> int_to_str(n) <> ")"
    BareI32(n)   -> "i32(" <> int_to_str(n) <> ")"
    BareI64(n)   -> "i64(" <> int_to_str(n) <> ")"
    BareF32(f)   -> "f32(" <> float_to_str(f) <> ")"
    BareF64(f)   -> "f64(" <> float_to_str(f) <> ")"
    BareBool(b)  -> case b { True -> "true" False -> "false" }
    BareStr(s)   -> "\"" <> s <> "\""
    BareData(b)  -> "data[" <> int_to_str(bit_array.byte_size(b)) <> "]"
    BareVoid     -> "void"
    BareOptional(Error(Nil)) -> "optional(none)"
    BareOptional(Ok(inner))  -> "optional(" <> bare_value_to_string(inner) <> ")"
    BareList(items) ->
      "[" <> string_join(list.map(items, bare_value_to_string), ", ") <> "]"
    BareMap(pairs) ->
      "{" <> string_join(list.map(pairs, fn(p) {
        bare_value_to_string(p.0) <> ": " <> bare_value_to_string(p.1)
      }), ", ") <> "}"
    BareUnion(tag, inner) ->
      "union<" <> int_to_str(tag) <> ">(" <> bare_value_to_string(inner) <> ")"
    BareStruct(fields) ->
      "struct{" <> string_join(list.map(fields, fn(f) {
        f.0 <> ": " <> bare_value_to_string(f.1)
      }), ", ") <> "}"
  }
}

@external(erlang, "erlang", "float_to_binary")
fn erl_float_to_binary(f: Float) -> BitArray

fn float_to_str(f: Float) -> String {
  case bit_array.to_string(erl_float_to_binary(f)) {
    Ok(s) -> s
    Error(_) -> "<float>"
  }
}

fn string_join(parts: List(String), sep: String) -> String {
  case parts {
    []  -> ""
    [x] -> x
    [x, ..rest] -> x <> sep <> string_join(rest, sep)
  }
}
