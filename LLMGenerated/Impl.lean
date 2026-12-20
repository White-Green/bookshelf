import Spec.Spec
import PddPersistSQLite.Driver.Protocol

namespace Bookshelf
open PddHttp.Generated
open PddPersistSQLite.Service SQLiteFormal

def initialState : Surface := { books := [], nextId := 1 }

def change (i : Input) (s : Surface) : Properties.Reply × Surface :=
  match i with
  | .health _ => (.healthNoContent, s)
  | .createBook p =>
    (.createBookCreated { id := s.nextId, title := p.title },
      { books := s.books ++ [{ id := s.nextId, title := p.title }], nextId := s.nextId + 1 })
  | .listBooks _ => (.listBooksOk (s.books.map fun b => { id := b.id, title := b.title }), s)
  | .getBook p =>
    match Spec.findBook s p.bookId with
    | some b => (.getBookOk { id := b.id, title := b.title }, s)
    | none => (.getBookNotFound, s)
  | .updateBook p =>
    match Spec.findBook s p.bookId with
    | some b => (.updateBookOk { id := b.id, title := p.title },
      { s with books := s.books.map fun b => if b.id == p.bookId then { b with title := p.title } else b })
    | none => (.updateBookNotFound, s)
  | .deleteBook p =>
    match Spec.findBook s p.bookId with
    | some _ => (.deleteBookNoContent, { s with books := s.books.filter fun b => b.id != p.bookId })
    | none => (.deleteBookNotFound, s)

/-- A field consists of tagged characters followed by an end marker.
    The blob preserves arbitrary Unicode (including NUL) and unbounded binary IDs. -/
def encodeField : List Char → List Char
  | [] => ['e']
  | c :: cs => 'c' :: c :: encodeField cs

def encodeFields : List (List Char) → List Char
  | [] => []
  | f :: fs => encodeField f ++ encodeFields fs

def decodeFields : List Char → Option (List (List Char))
  | [] => some []
  | 'e' :: cs => do
    let rest ← decodeFields cs
    pure ([] :: rest)
  | 'c' :: c :: cs => do
    let f :: fs ← decodeFields cs | none
    pure ((c :: f) :: fs)
  | _ => none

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

def bookFields : List State.Book → List (List Char)
  | [] => []
  | b :: bs => natField b.id :: b.title.toList :: bookFields bs

def decodeBooks : List (List Char) → Option (List State.Book)
  | [] => some []
  | n :: title :: rest => do
    let id ← decodeNat n
    let books ← decodeBooks rest
    pure ({ id := id, title := String.ofList title } :: books)
  | _ => none

def encodeState (s : Surface) : ByteArray :=
  (String.ofList (encodeFields (natField s.nextId :: bookFields s.books))).toUTF8

def decodeState (blob : ByteArray) : Option Surface := do
  let str ← String.fromUTF8? blob
  let n :: rest ← decodeFields str.toList | none
  let nextId ← decodeNat n
  let books ← decodeBooks rest
  pure { books := books, nextId := nextId }

def stateTable : TableSchema :=
  { name := "bookshelf_state", columns := [{ name := "snapshot", affinity := .blob, notNull := true }] }

def snapshot (s : Surface) : Row := ⟨[("snapshot", .blob (encodeState s))]⟩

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
