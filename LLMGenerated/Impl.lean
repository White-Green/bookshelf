import Spec.Spec
import PddPersistSQLite.Driver.Protocol
import LLMGenerated.Migration

namespace Bookshelf
open PddHttp.Generated
open PddPersistSQLite.Service SQLiteFormal

def initialState : Surface := { books := [], nextId := 1 }

abbrev coverTooLong (cover : Option String) : Prop :=
  (cover.map (·.toList.length)).getD 0 > 524288

def bookBody (b : State.Book) : Properties.BookBody :=
  { id := b.id, title := b.title, coverUrl := b.coverUrl }

def change (i : Input) (s : Surface) : Properties.Reply × Surface :=
  match i with
  | .health _ => (.healthNoContent, s)
  | .createBook p =>
    if coverTooLong p.coverUrl then (.createBookBadRequest, s)
    else
      let book : State.Book := { id := s.nextId, title := p.title, coverUrl := p.coverUrl }
      (.createBookCreated (bookBody book), { books := s.books ++ [book], nextId := s.nextId + 1 })
  | .listBooks _ => (.listBooksOk (s.books.map bookBody), s)
  | .getBook p =>
    match Spec.findBook s p.bookId with
    | some b => (.getBookOk (bookBody b), s)
    | none => (.getBookNotFound, s)
  | .updateBook p =>
    if coverTooLong p.coverUrl then (.updateBookBadRequest, s)
    else
      let edit (b : State.Book) := { b with title := p.title, coverUrl := p.coverUrl }
      match Spec.findBook s p.bookId with
      | some b => (.updateBookOk (bookBody (edit b)),
        { s with books := s.books.map fun b => if b.id == p.bookId then edit b else b })
      | none => (.updateBookNotFound, s)
  | .deleteBook p =>
    match Spec.findBook s p.bookId with
    | some _ => (.deleteBookNoContent, { s with books := s.books.filter fun b => b.id != p.bookId })
    | none => (.deleteBookNotFound, s)

/-- A field consists of tagged characters followed by an end marker.
    The blob preserves arbitrary Unicode (including NUL) and unbounded binary IDs. -/
def encodeField (field : List Char) : List Char :=
  field.flatMap (fun c => ['c', c]) ++ ['e']

def encodeFields (fields : List (List Char)) : List Char :=
  fields.flatMap encodeField

def decodeFieldsLoop : List Char → List Char → List (List Char) → Option (List (List Char))
  | [], [], fields => some fields.reverse
  | 'e' :: rest, field, fields => decodeFieldsLoop rest [] (field.reverse :: fields)
  | 'c' :: c :: rest, field, fields => decodeFieldsLoop rest (c :: field) fields
  | _, _, _ => none

def decodeFields (data : List Char) : Option (List (List Char)) :=
  decodeFieldsLoop data [] []

/-- Least-significant-bit-first binary representation of a natural number.
    No SQLite integer size bound or decimal parser is involved. -/
def natField (n : Nat) : List Char :=
  if h : n = 0 then [] else
    (if n % 2 = 0 then '0' else '1') :: natField (n / 2)
termination_by n
decreasing_by exact Nat.div_lt_self (Nat.pos_of_ne_zero h) (by decide)

def decodeNat : List Char → Option Nat
  | [] => some 0
  | '0' :: rest => (fun n => 2 * n) <$> decodeNat rest
  | '1' :: rest => (fun n => 2 * n + 1) <$> decodeNat rest
  | _ => none

def coverField : Option String → List Char
  | none => []
  | some url => 's' :: url.toList

def decodeCover : List Char → Option (Option String)
  | [] => some none
  | 's' :: url => some (some (String.ofList url))
  | _ => none

def bookFields (books : List State.Book) : List (List Char) :=
  books.flatMap fun b => [natField b.id, b.title.toList, coverField b.coverUrl]

def decodeBooks : List (List Char) → List State.Book → Option (List State.Book)
  | [], books => some books.reverse
  | n :: title :: cover :: rest, books => do
    let id ← decodeNat n
    let coverUrl ← decodeCover cover
    decodeBooks rest ({ id := id, title := String.ofList title, coverUrl := coverUrl } :: books)
  | _, _ => none

def legacyBookFields (books : List State.archive.S_BookId.Book) : List (List Char) :=
  books.flatMap fun b => [natField b.id, b.title.toList]

def decodeLegacyBooks : List (List Char) → List State.archive.S_BookId.Book →
    Option (List State.archive.S_BookId.Book)
  | [], books => some books.reverse
  | n :: title :: rest, books => do
    let id ← decodeNat n
    decodeLegacyBooks rest ({ id := id, title := String.ofList title } :: books)
  | _, _ => none

def encodeLegacyState (s : LegacyState) : ByteArray :=
  (String.ofList (encodeFields (natField s.nextId :: legacyBookFields s.books))).toUTF8

/-- The leading marker distinguishes the new format from legacy field tags. -/
def encodeState (s : Surface) : ByteArray :=
  (String.ofList ('v' :: encodeFields (natField s.nextId :: bookFields s.books))).toUTF8

def decodeCurrentState (data : List Char) : Option Surface := do
  let n :: rest ← decodeFields data | none
  let nextId ← decodeNat n
  let books ← decodeBooks rest []
  pure { books := books, nextId := nextId }

def decodeLegacyState (data : List Char) : Option LegacyState := do
  let n :: rest ← decodeFields data | none
  let nextId ← decodeNat n
  let books ← decodeLegacyBooks rest []
  pure { books := books, nextId := nextId }

def decodeSnapshot : List Char → Option Surface
  | 'v' :: data => decodeCurrentState data
  | data => migrateState <$> decodeLegacyState data

def decodeState (blob : ByteArray) : Option Surface := do
  let str ← String.fromUTF8? blob
  decodeSnapshot str.toList

def stateTable : TableSchema :=
  { name := "bookshelf_state", columns := [{ name := "snapshot", affinity := .blob, notNull := true }] }

def snapshot (data : ByteArray) : Row := ⟨[("snapshot", .blob data)]⟩

def readState : BoundStatement :=
  { statement := .select { table := stateTable.name, projection := ["snapshot"] } }

def insertState (s : Surface) : BoundStatement :=
  { statement := .insert { table := stateTable.name, values := [("snapshot", .value (.blob (encodeState s)))] } }

def updateState (s : Surface) : BoundStatement :=
  { statement := .update { table := stateTable.name, assignments := [("snapshot", .value (.blob (encodeState s)))] } }

def malformed : PddPersist.Failure :=
  TransactionProgram.codecFailure .execute "invalid bookshelf snapshot"

def output (i : Input) (s : Surface) : PddHttp.StatusSpec.Output Properties.Reply :=
  .ok { response := (change i s).1 }

def transaction (i : Input) : TransactionProgram (PddHttp.StatusSpec.Output Properties.Reply) := do
  let status ← TransactionProgram.execute { statement := .schemaIsEmpty }
  match status with
  | .selected ["empty"] [⟨[("empty", .integer 1)]⟩] =>
    let _ ← TransactionProgram.execute { statement := .createTable stateTable }
    let _ ← TransactionProgram.execute (insertState (change i initialState).2)
    pure (output i initialState)
  | .selected ["empty"] [⟨[("empty", .integer 0)]⟩] =>
    let observed ← TransactionProgram.execute readState
    match observed with
    | .selected ["snapshot"] [⟨[("snapshot", .blob data)]⟩] =>
      match decodeState data with
      | some s =>
        let _ ← TransactionProgram.execute (updateState (change i s).2)
        pure (output i s)
      | none => .abort malformed
    | _ => .abort malformed
  | _ => .abort malformed

def command (i : Input) : Effect (PddHttp.StatusSpec.Output Properties.Reply) :=
  .transaction .immediate (transaction i)

def handle : HttpServer.RuntimeProgram Effect :=
  fun i => .call (command i) .pure

end Bookshelf
