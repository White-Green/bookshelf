import LLMGenerated.Impl
import State.archive.S_BookCover.FromParent

namespace Bookshelf
open PddHttp.Generated PddHttp PddCore PddHttp.History
open SQLiteFormal PddPersistSQLite.Service

theorem decodeField_append (field tail reversed : List Char) (fields : List (List Char)) :
    decodeFieldsLoop (encodeField field ++ tail) reversed fields =
      decodeFieldsLoop tail [] ((reversed.reverse ++ field) :: fields) := by
  induction field generalizing reversed with
  | nil => simp [encodeField, decodeFieldsLoop]
  | cons c cs ih =>
    have encoded : encodeField (c :: cs) ++ tail = 'c' :: c :: (encodeField cs ++ tail) := by
      simp [encodeField, List.append_assoc]
    rw [encoded]
    change decodeFieldsLoop (encodeField cs ++ tail) (c :: reversed) fields = _
    rw [ih]
    simp [List.append_assoc]

theorem decodeFieldsLoop_encode (fields acc : List (List Char)) :
    decodeFieldsLoop (encodeFields fields) [] acc = some (acc.reverse ++ fields) := by
  induction fields generalizing acc with
  | nil => simp [encodeFields, decodeFieldsLoop]
  | cons field fields ih =>
    change decodeFieldsLoop (encodeField field ++ encodeFields fields) [] acc = _
    rw [decodeField_append]
    simpa [List.append_assoc] using ih (field :: acc)

theorem decodeFields_encode (fields : List (List Char)) :
    decodeFields (encodeFields fields) = some fields := by
  simpa [decodeFields] using decodeFieldsLoop_encode fields []

theorem decodeNat_field (n : Nat) : decodeNat (natField n) = some n := by
  rw [natField]
  split
  · rename_i zero
    subst n
    rfl
  · rename_i nonzero
    have ih := decodeNat_field (n / 2)
    by_cases even : n % 2 = 0
    · simp [even, decodeNat, ih]
      omega
    · simp [even, decodeNat, ih]
      omega
termination_by n
decreasing_by apply Nat.div_lt_self <;> omega

theorem decodeCover_field (cover : Option String) : decodeCover (coverField cover) = some cover := by
  cases cover <;> simp [decodeCover, coverField, String.ofList_toList]

theorem decodeBooks_encode (books acc : List State.Book) :
    decodeBooks (bookFields books) acc = some (acc.reverse ++ books) := by
  induction books generalizing acc with
  | nil => simp [bookFields, decodeBooks]
  | cons b books ih =>
    change decodeBooks (natField b.id :: b.title.toList :: coverField b.coverUrl :: bookFields books) acc = _
    simp only [decodeBooks, decodeNat_field, decodeCover_field, Bind.bind, Option.bind,
      String.ofList_toList]
    simpa [List.append_assoc] using ih (b :: acc)

theorem decodeLegacyBooks_encode (books acc : List State.archive.S_BookId.Book) :
    decodeLegacyBooks (legacyBookFields books) acc = some (acc.reverse ++ books) := by
  induction books generalizing acc with
  | nil => simp [legacyBookFields, decodeLegacyBooks]
  | cons b books ih =>
    change decodeLegacyBooks (natField b.id :: b.title.toList :: legacyBookFields books) acc = _
    simp only [decodeLegacyBooks, decodeNat_field, Bind.bind, Option.bind, String.ofList_toList]
    simpa [List.append_assoc] using ih (b :: acc)

theorem utf8_roundtrip (s : String) : String.fromUTF8? s.toUTF8 = some s := by
  unfold String.fromUTF8?
  have h : s.toUTF8.IsValidUTF8 := s.isValidUTF8
  rw [dif_pos h]
  rfl

theorem decodeState_encode (s : Surface) : decodeState (encodeState s) = some s := by
  simp only [decodeState, encodeState, utf8_roundtrip, Bind.bind, Option.bind,
    String.toList_ofList, decodeSnapshot, decodeCurrentState, decodeFields_encode, decodeNat_field,
    decodeBooks_encode, List.reverse_nil, List.nil_append]
  rfl

theorem decodeSnapshot_legacy (n : List Char) (fields : List (List Char)) :
    decodeSnapshot (encodeFields (n :: fields)) =
      migrateState <$> decodeLegacyState (encodeFields (n :: fields)) := by
  cases n <;> rfl

theorem decodeState_encodeLegacy (s : LegacyState) :
    decodeState (encodeLegacyState s) = some (migrateState s) := by
  simp only [decodeState, encodeLegacyState, utf8_roundtrip, Bind.bind, Option.bind,
    String.toList_ofList, decodeSnapshot_legacy, decodeLegacyState, decodeFields_encode,
    decodeNat_field, decodeLegacyBooks_encode, List.reverse_nil, List.nil_append]
  rfl

theorem migrateState_correct (s : LegacyState) :
    State.archive.S_BookCover.migrate s (migrateState s) :=
  ⟨rfl, rfl⟩

def coversFit (s : Surface) : Prop :=
  ∀ book ∈ s.books, ¬ coverTooLong book.coverUrl

def validState (s : Surface) : Prop :=
  surfaceInvariant s ∧ coversFit s

theorem initialValid : validState initialState := by
  constructor
  · change State.invariant initialState
    simp [initialState, State.invariant]
  · simp [coversFit, initialState]

theorem migrateState_valid (s : LegacyState) (valid : State.archive.S_BookId.invariant s) :
    validState (migrateState s) := by
  have ids : ((migrateState s).books.map (·.id)) = s.books.map (·.id) := by
    simp [migrateState, migrateBook, List.map_map, Function.comp_def]
  refine ⟨?_, ?_⟩
  · change State.invariant (migrateState s)
    refine ⟨valid.1, ids ▸ valid.2.1, ?_⟩
    intro b mem
    obtain ⟨old, present, rfl⟩ := List.mem_map.mp mem
    exact valid.2.2 old present
  · intro b mem
    obtain ⟨_, _, rfl⟩ := List.mem_map.mp mem
    simp [migrateBook, coverTooLong]

theorem ids_update (books : List State.Book) (id : Nat) (title : String) (cover : Option String) :
    (books.map (fun b => if b.id == id then { b with title := title, coverUrl := cover } else b)).map
      (·.id) = books.map (·.id) := by
  induction books with
  | nil => rfl
  | cons b bs ih =>
    simp only [List.map_cons, ih]
    split <;> rfl

theorem valid_change (i : Input) (s : Surface) (h : validState s) : validState (change i s).2 := by
  have ⟨inv, covers⟩ := h
  change State.invariant s at inv
  rcases inv with ⟨positive, unique, bounds⟩
  cases i with
  | health p | listBooks p => exact h
  | createBook p =>
    simp only [change]
    split
    · exact h
    · rename_i fits
      refine ⟨⟨Nat.succ_pos _, ?_, ?_⟩, ?_⟩
      · rw [List.map_append, List.nodup_append]
        refine ⟨unique, by simp, ?_⟩
        intro a ha b hb eq
        obtain ⟨book, mem, rfl⟩ := List.mem_map.mp ha
        simp at hb
        have := (bounds book mem).2
        omega
      · intro b mem
        rcases List.mem_append.mp mem with prior | new
        · have := bounds b prior
          exact ⟨this.1, Nat.lt_trans this.2 (Nat.lt_succ_self _)⟩
        · cases List.mem_singleton.mp new
          exact ⟨positive, Nat.lt_succ_self _⟩
      · intro b mem
        rcases List.mem_append.mp mem with prior | new
        · exact covers b prior
        · cases List.mem_singleton.mp new
          exact fits
  | getBook p =>
    simp only [change]
    split <;> exact h
  | updateBook p =>
    simp only [change]
    split
    · exact h
    · rename_i fits
      split
      · refine ⟨⟨positive, ?_, ?_⟩, ?_⟩
        · simpa only [ids_update] using unique
        · intro book mem
          obtain ⟨old, oldMem, rfl⟩ := List.mem_map.mp mem
          have hb := bounds old oldMem
          split <;> exact hb
        · intro book mem
          obtain ⟨old, oldMem, rfl⟩ := List.mem_map.mp mem
          split
          · exact fits
          · exact covers old oldMem
      · exact h
  | deleteBook p =>
    simp only [change]
    split
    · refine ⟨⟨positive, unique.sublist (List.filter_sublist.map _), ?_⟩, ?_⟩
      · exact fun book mem => bounds book (List.mem_filter.mp mem).1
      · exact fun book mem => covers book (List.mem_filter.mp mem).1
    · exact h

def image (data : ByteArray) : DatabaseState :=
  { schema := ⟨[stateTable]⟩,
    tables := [(stateTable.name, ⟨stateTable, [snapshot data]⟩)] }

def represents (s : Surface) (w : DatabaseState) : Prop :=
  validState s ∧ ((∃ data, w = image data ∧ decodeState data = some s) ∨
    (w = PddPersistSQLite.emptyDatabase ∧ s = initialState))

theorem represents_image (s : Surface) (valid : validState s) :
    represents s (image (encodeState s)) :=
  ⟨valid, .inl ⟨_, rfl, decodeState_encode s⟩⟩

theorem represents_legacy (s : LegacyState) (valid : State.archive.S_BookId.invariant s) :
    represents (migrateState s) (image (encodeLegacyState s)) :=
  ⟨migrateState_valid s valid, .inl ⟨_, rfl, decodeState_encodeLegacy s⟩⟩

theorem represents_empty : represents initialState PddPersistSQLite.emptyDatabase :=
  ⟨initialValid, .inr ⟨rfl, rfl⟩⟩

abbrev model : Shared Input Surface Effect Properties.Reply where
  ops := storeProtocol.ops
  failed := storeProtocol.failed
  recover := storeProtocol.recover
  current := 0
  previous := Fin.elim0
  initial := fun w => ∃ s, represents s w
  represents := represents
  action := fun c s out t events =>
    validState s ∧ out = output c.input s ∧ t = (change c.input s).2 ∧ events = []
  invariant := surfaceInvariant
  authorized := fun _ _ => True

theorem startup : Spec.Startup model :=
  ⟨rfl, ⟨initialState, represents_empty⟩, represents_empty⟩

theorem snapshotTableValid (data : ByteArray) :
    TableStateWellFormed ⟨stateTable, [snapshot data]⟩ := by
  refine ⟨by simp [stateTable], ?_, ?_⟩
  · intro row mem
    cases List.mem_singleton.mp mem
    refine ⟨by simp [snapshot], ?_, ?_⟩
    · intro column mem
      cases List.mem_singleton.mp mem
      exact ⟨.blob data, rfl, trivial, by simp⟩
    · intro cell mem
      cases List.mem_singleton.mp mem
      exact ⟨_, List.mem_singleton_self _, rfl⟩
  · intro column mem constrained
    cases List.mem_singleton.mp mem
    simp at constrained

theorem imageValid (data : ByteArray) : DatabaseStateWellFormed (image data) := by
  refine ⟨by simp [image], by simp [image], ?_, ?_, ?_⟩
  · intro sch mem
    cases List.mem_singleton.mp mem
    exact ⟨_, rfl, rfl, snapshotTableValid data⟩
  · intro n t mem
    simp only [image, List.mem_singleton, Prod.mk.injEq] at mem
    rcases mem with ⟨rfl, rfl⟩
    exact ⟨rfl, List.mem_singleton_self _, snapshotTableValid data⟩
  · simp [ForeignKeysHold, image, stateTable]

/-- A successful execution of this concrete reified program, with its
    statement trace retained in the trusted SQLite semantics. -/
def CanReturn (program : TransactionProgram α) (before : DatabaseState)
    (value : α) (after : DatabaseState) : Prop :=
  ∃ trace, TransactionProgramRuns program before (.ok value) after trace

namespace CanReturn

theorem pure (value : α) (db : DatabaseState) :
    CanReturn (.pure value) db value db := ⟨[], .pure value db⟩

theorem execute {stmt : BoundStatement} {result : StatementResult}
    {before after : DatabaseState} (step : SuccessfulStatementStep before stmt result after) :
    CanReturn (TransactionProgram.execute stmt) before result after := by
  refine ⟨[_], .step _ _ _ _ _ _ _ [] (.succeeded step) ?_⟩
  cases step <;> exact .pure _ _

theorem bind {p : TransactionProgram α} {k : α → TransactionProgram β}
    {before mid after : DatabaseState} {a : α} {b : β}
    (first : CanReturn p before a mid) (rest : CanReturn (k a) mid b after) :
    CanReturn (p >>= k) before b after := by
  obtain ⟨xs, run⟩ := first
  obtain ⟨ys, tail⟩ := rest
  refine ⟨xs ++ ys, ?_⟩
  induction p generalizing before xs with
  | pure => cases run; exact tail
  | abort => cases run
  | step stmt next ih =>
    cases run with
    | step _ _ _ _ _ observed _ _ statement continuation =>
      exact .step _ _ _ _ _ _ _ _ statement (ih observed _ continuation)

theorem bind_iff {p : TransactionProgram α} {k : α → TransactionProgram β}
    {before after : DatabaseState} {b : β} :
    CanReturn (p >>= k) before b after ↔
      ∃ a mid, CanReturn p before a mid ∧ CanReturn (k a) mid b after := by
  constructor
  · rintro ⟨_, run⟩
    obtain ⟨a, mid, firstTrace, restTrace, first, rest, _⟩ := TransactionProgramRuns.splitBind p k run
    exact ⟨a, mid, ⟨firstTrace, first⟩, ⟨restTrace, rest⟩⟩
  · rintro ⟨_, _, first, rest⟩
    exact first.bind rest

theorem committed {p : TransactionProgram α} {before after : DatabaseState} {a : α}
    (h : CanReturn p before a after) (mode : TransactionMode) :
    Committed (.transaction mode p) before a after := by
  obtain ⟨_, run⟩ := h
  exact ⟨_, .transaction _ _ _ _ _ _ run⟩

end CanReturn

def blank : DatabaseState :=
  { schema := ⟨[stateTable]⟩, tables := [(stateTable.name, ⟨stateTable, []⟩)] }

theorem blankTableValid : TableStateWellFormed ⟨stateTable, []⟩ := by
  refine ⟨by simp [stateTable], by simp, ?_⟩
  intro column _ _
  trivial

theorem blankValid : DatabaseStateWellFormed blank := by
  refine ⟨by simp [blank], by simp [blank], ?_, ?_, ?_⟩
  · intro sch mem
    cases List.mem_singleton.mp mem
    exact ⟨_, rfl, rfl, blankTableValid⟩
  · intro n t mem
    simp only [blank, List.mem_singleton, Prod.mk.injEq] at mem
    rcases mem with ⟨rfl, rfl⟩
    exact ⟨rfl, List.mem_singleton_self _, blankTableValid⟩
  · simp [ForeignKeysHold, blank, stateTable]

theorem createPath :
    CanReturn (TransactionProgram.execute { statement := .createTable stateTable })
      PddPersistSQLite.emptyDatabase (.changed 0) blank := by
  apply CanReturn.execute
  apply SuccessfulStatementStep.createTableOk
  exact ⟨rfl, by simp [PddPersistSQLite.emptyDatabase], rfl, blankValid⟩

theorem insertPath (s : Surface) :
    CanReturn (TransactionProgram.execute (insertState s)) blank (.changed 1) (image (encodeState s)) := by
  apply CanReturn.execute
  apply SuccessfulStatementStep.insertOk
  refine ⟨⟨stateTable, []⟩, snapshot (encodeState s), rfl, by simp, ?_, rfl, rfl, rfl, imageValid (encodeState s)⟩
  intro assignment mem
  cases List.mem_singleton.mp mem
  trivial

theorem selectPath (data : ByteArray) :
    CanReturn (TransactionProgram.execute readState) (image data)
      (.selected ["snapshot"] [snapshot data]) (image data) := by
  apply CanReturn.execute
  exact SuccessfulStatementStep.selectOk _ _ _ _
    ⟨⟨stateTable, [snapshot data]⟩, rfl, by simp, by simp, by simp, rfl⟩

theorem updatePath (data : ByteArray) (t : Surface) :
    CanReturn (TransactionProgram.execute (updateState t)) (image data)
      (.changed 1) (image (encodeState t)) := by
  apply CanReturn.execute
  apply SuccessfulStatementStep.updateOk
  refine ⟨⟨stateTable, [snapshot data]⟩, [snapshot (encodeState t)], rfl, by simp, ?_, ?_, rfl, rfl, imageValid (encodeState t)⟩
  · intro assignment mem
    cases List.mem_singleton.mp mem
    trivial
  · simp

theorem execute_success {stmt : BoundStatement} {w t : DatabaseState} {v : StatementResult}
    (run : CanReturn (TransactionProgram.execute stmt) w v t) :
    SuccessfulStatementStep w stmt v t := by
  obtain ⟨_, run⟩ := run
  cases run with
  | step _ _ _ _ _ _ _ _ step rest =>
    cases step with
    | failedNoChange => cases rest
    | succeeded step =>
      have original := step
      cases step <;> cases rest <;> exact original

theorem schemaPath (w : DatabaseState) :
    CanReturn (TransactionProgram.execute {statement := .schemaIsEmpty}) w
      (.selected ["empty"] [⟨[("empty", boolValue (w.schema.tables.isEmpty && w.tables.isEmpty))]⟩]) w :=
  CanReturn.execute (.schemaIsEmpty _ _)

theorem schema_unique {w t : DatabaseState} {v : StatementResult}
    (h : CanReturn (TransactionProgram.execute {statement := .schemaIsEmpty}) w v t) :
    v = .selected ["empty"] [⟨[("empty", boolValue (w.schema.tables.isEmpty && w.tables.isEmpty))]⟩] ∧ t = w := by
  have h := execute_success h
  cases h
  exact ⟨rfl, rfl⟩

theorem create_unique {v : StatementResult} {w : DatabaseState}
    (h : CanReturn (TransactionProgram.execute {statement := .createTable stateTable})
      PddPersistSQLite.emptyDatabase v w) : v = .changed 0 ∧ w = blank := by
  have h := execute_success h
  cases h with
  | createTableOk _ _ _ effect => exact ⟨rfl, effect.2.2.1⟩

theorem insert_unique (s : Surface) {v : StatementResult} {w : DatabaseState}
    (h : CanReturn (TransactionProgram.execute (insertState s)) blank v w) :
    v = .changed 1 ∧ w = image (encodeState s) := by
  have h := execute_success h
  cases h with
  | insertOk _ _ _ _ effect =>
    obtain ⟨table, row, lookup, _, _, cells, after, changed, _⟩ := effect
    have eq : table = ⟨stateTable, []⟩ := Option.some.inj lookup.symm
    subst table
    have eq : (snapshot (encodeState s)).cells = row.cells := Except.ok.inj cells
    have same : row = snapshot (encodeState s) := by
      cases row
      exact congrArg Row.mk eq.symm
    subst row
    exact ⟨congrArg StatementResult.changed changed, after⟩

theorem select_unique (data : ByteArray) {v : StatementResult} {w : DatabaseState}
    (h : CanReturn (TransactionProgram.execute readState) (image data) v w) :
    v = .selected ["snapshot"] [snapshot data] ∧ w = image data := by
  have h := execute_success h
  cases h with
  | selectOk _ _ selected sound =>
    obtain ⟨table, lookup, _, _, _, rows⟩ := sound
    have eq : table = ⟨stateTable, [snapshot data]⟩ := Option.some.inj lookup.symm
    subst table
    have eq : selected = [snapshot data] := (Except.ok.inj rows).symm
    subst_vars
    exact ⟨rfl, rfl⟩

theorem update_unique (data : ByteArray) (t : Surface) {v : StatementResult} {w : DatabaseState}
    (h : CanReturn (TransactionProgram.execute (updateState t)) (image data) v w) :
    v = .changed 1 ∧ w = image (encodeState t) := by
  have h := execute_success h
  cases h with
  | updateOk _ _ _ changed effect =>
    obtain ⟨table, rows, lookup, _, _, _, computed, after, _⟩ := effect
    have eq : table = ⟨stateTable, [snapshot data]⟩ := Option.some.inj lookup.symm
    subst table
    have eq : ([snapshot (encodeState t)], 1) = (rows, _) := Except.ok.inj computed
    cases eq
    exact ⟨rfl, after⟩

theorem pure_unique {α : Type} {v result : α} {w t : DatabaseState}
    (h : CanReturn (.pure v) w result t) : result = v ∧ t = w := by
  obtain ⟨_, run⟩ := h
  cases run
  exact ⟨rfl, rfl⟩

theorem transaction_path (i : Input) (s : Surface) (w : DatabaseState)
    (h : represents s w) :
    CanReturn (transaction i) w (output i s) (image (encodeState (change i s).2)) := by
  rcases h.2 with ⟨data, rfl, decoded⟩ | ⟨rfl, rfl⟩
  · unfold transaction
    rw [CanReturn.bind_iff]
    refine ⟨_, _, schemaPath (image data), ?_⟩
    change CanReturn (do
      let observed ← TransactionProgram.execute readState
      match observed with
      | .selected ["snapshot"] [⟨[("snapshot", .blob data)]⟩] =>
        match decodeState data with
        | some st =>
          let _ ← TransactionProgram.execute (updateState (change i st).2)
          pure (output i st)
        | none => .abort malformed
      | _ => .abort malformed) (image data) (output i s) _
    rw [CanReturn.bind_iff]
    refine ⟨_, _, selectPath data, ?_⟩
    simp only [snapshot, decoded]
    rw [CanReturn.bind_iff]
    exact ⟨_, _, updatePath data (change i s).2, .pure _ _⟩
  · unfold transaction
    rw [CanReturn.bind_iff]
    refine ⟨_, _, schemaPath PddPersistSQLite.emptyDatabase, ?_⟩
    change CanReturn (do
      let _ ← TransactionProgram.execute { statement := .createTable stateTable }
      let _ ← TransactionProgram.execute (insertState (change i initialState).2)
      pure (output i initialState)) PddPersistSQLite.emptyDatabase (output i initialState) _
    rw [CanReturn.bind_iff]
    refine ⟨_, _, createPath, ?_⟩
    rw [CanReturn.bind_iff]
    exact ⟨_, _, insertPath (change i initialState).2, .pure _ _⟩

theorem transaction_unique (i : Input) (s : Surface) (w : DatabaseState)
    (h : represents s w) {out : PddHttp.StatusSpec.Output Properties.Reply} {w' : DatabaseState}
    (run : CanReturn (transaction i) w out w') :
    out = output i s ∧ w' = image (encodeState (change i s).2) := by
  rcases h.2 with ⟨data, rfl, decoded⟩ | ⟨rfl, rfl⟩
  · unfold transaction at run
    obtain ⟨_, _, first, rest⟩ := CanReturn.bind_iff.mp run
    obtain ⟨rfl, rfl⟩ := schema_unique first
    obtain ⟨_, _, read, rest⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨rfl, rfl⟩ := select_unique data read
    simp only [snapshot, decoded] at rest
    obtain ⟨_, _, write, tail⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨_, rfl⟩ := update_unique data _ write
    exact pure_unique tail
  · unfold transaction at run
    obtain ⟨_, _, first, rest⟩ := CanReturn.bind_iff.mp run
    obtain ⟨rfl, rfl⟩ := schema_unique first
    obtain ⟨_, _, create, rest⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨_, rfl⟩ := create_unique create
    obtain ⟨_, _, insert, tail⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨_, rfl⟩ := insert_unique _ insert
    exact pure_unique tail

/-- A read-only health request can migrate a legacy snapshot without changing the surface state. -/
theorem legacy_migration_path (p : HealthInputPayload) (s : LegacyState)
    (valid : State.archive.S_BookId.invariant s) :
    CanReturn (transaction (.health p)) (image (encodeLegacyState s))
      (output (.health p) (migrateState s)) (image (encodeState (migrateState s))) ∧
    State.archive.S_BookCover.migrate s (migrateState s) :=
  ⟨transaction_path (.health p) _ _ (represents_legacy s valid), migrateState_correct s⟩

theorem committed_unique (i : Input) (s : Surface) (w : DatabaseState)
    (h : represents s w) {out : PddHttp.StatusSpec.Output Properties.Reply} {w' : DatabaseState}
    (run : Committed (command i) w out w') :
    out = output i s ∧ w' = image (encodeState (change i s).2) := by
  obtain ⟨_, run⟩ := run
  cases run with
  | transaction _ _ _ _ _ trace run => exact transaction_unique i s w h ⟨trace, run⟩

theorem live :
    model.Concurrent handle ∧ CanServe model.ops model.failed (model.dispatch handle) model.initial := by
  unfold Shared.Concurrent
  have actual : model.dispatch handle = (fun c => EffectProgram.call (command c.input) .pure) := by
    funext c
    simp [Shared.dispatch, Shared.archived, handle]
  rw [actual]
  apply (atomicLinearizable model.ops model.failed (fun c => command c.input) model.recover model.initial model.represents model.action)
  · exact ⟨PddPersistSQLite.emptyDatabase, initialState, represents_empty⟩
  · exact fun _ h => h
  · rintro c w ⟨s, hs⟩
    exact ⟨_, _, [], (storeProtocol_step_iff (ctx := c.context)).mpr ⟨(transaction_path c.input s w hs).committed .immediate, rfl⟩⟩
  · intro actor s w w' hs rec
    cases (storeProtocol_recover_iff (actor := actor)).mp rec
    exact hs
  · intro c s w out w' events hs step
    obtain ⟨run, rfl⟩ := (storeProtocol_step_iff (ctx := c.context)).mp step
    obtain ⟨rfl, rfl⟩ := committed_unique c.input s w hs run
    exact ⟨_, ⟨hs.1, rfl, rfl, rfl⟩, represents_image _ (valid_change c.input s hs.1)⟩
  · intro c s w w' events hs fail
    obtain ⟨rolled | ⟨out, run⟩, rfl⟩ := (storeProtocol_failed_iff (ctx := c.context)).mp fail
    · cases rolled
      exact .inl ⟨hs, rfl⟩
    · obtain ⟨rfl, rfl⟩ := committed_unique c.input s w hs run
      exact .inr ⟨_, _, ⟨hs.1, rfl, rfl, rfl⟩,
        represents_image _ (valid_change c.input s hs.1)⟩

theorem book_json_fields (id : Nat) (title : String) (cover : Option String) :
    let json := Properties.toJsonBookBody ⟨id, title, cover⟩
    let object := Std.TreeMap.Raw.ofList
      ([("id", Lean.toJson id), ("title", Lean.toJson title)] ++
        match cover with
        | none => []
        | some url => [("coverUrl", Lean.Json.str url)])
    json.getObjVal? "id" = .ok (Lean.toJson id) ∧
    json.getObjVal? "title" = .ok (Lean.toJson title) ∧
    json.getObj? = .ok object ∧ object.get? "coverUrl" = cover.map Lean.Json.str := by
  cases cover <;> exact ⟨rfl, rfl, rfl, rfl⟩

theorem book_json_roundtrip (b : Properties.BookBody) (positive : 0 < b.id)
    (fits : ¬ coverTooLong b.coverUrl) : Lean.fromJson? (Lean.toJson b) = .ok b := by
  obtain ⟨id, title, cover⟩ := b
  obtain ⟨idRead, titleRead, objectRead, coverRead⟩ := book_json_fields id title cover
  have natRead : (Lean.fromJson? (Lean.toJson id) : Except String Nat) = .ok id := rfl
  have strRead (s : String) : (Lean.fromJson? (Lean.toJson s) : Except String String) = .ok s := rfl
  have coverValueRead (s : String) : (Lean.fromJson? (.str s) : Except String String) = .ok s := rfl
  have hn : ¬ id < 1 := by
    change 0 < id at positive
    omega
  change Properties.fromJsonBookBody (Properties.toJsonBookBody ⟨id, title, cover⟩) =
    .ok ⟨id, title, cover⟩
  cases cover with
  | none =>
    simp only [Properties.fromJsonBookBody, objectRead, idRead, titleRead, coverRead,
      Option.map_none, natRead, strRead, Bind.bind, Except.bind, Pure.pure, Except.pure, if_neg hn]
    rfl
  | some url =>
    have bound : ¬ url.toList.length > 524288 := fits
    simp only [Properties.fromJsonBookBody, objectRead, idRead, titleRead, coverRead,
      Option.map_some, natRead, strRead, coverValueRead, Bind.bind, Except.bind, Pure.pure, Except.pure,
      if_neg hn, if_neg bound, Functor.map, Except.map]
    rfl

theorem books_json_roundtrip (bs : List Properties.BookBody)
    (valid : ∀ b ∈ bs, 0 < b.id ∧ ¬ coverTooLong b.coverUrl) :
    (Lean.fromJson? (Lean.toJson bs) : Except String (List Properties.BookBody)) = .ok bs := by
  have all : bs.mapM (fun b => (Lean.fromJson? (Lean.toJson b) : Except String Properties.BookBody)) = .ok bs := by
    induction bs with
    | nil => rfl
    | cons b bs ih =>
      have head := valid b List.mem_cons_self
      rw [List.mapM_cons, book_json_roundtrip b head.1 head.2,
        ih (fun x mem => valid x (List.mem_cons_of_mem _ mem))]
      rfl
  change Except.map Array.toList ((bs.toArray.map Lean.toJson).mapM
    (fun j => (Lean.fromJson? j : Except String Properties.BookBody))) = .ok bs
  rw [Array.mapM_map, List.mapM_toArray]
  change Except.map Array.toList (List.toArray <$> bs.mapM (fun b => (Lean.fromJson? (Lean.toJson b) : Except String Properties.BookBody))) = .ok bs
  rw [all]
  rfl

theorem createWire (p : CreateBookInputPayload) (b : Properties.BookBody) (pos : 0 < b.id)
    (fits : ¬ coverTooLong b.coverUrl) :
    ∃ raw, api.encode (.createBook p) {response := .createBookCreated b} = .ok raw ∧
      raw.line.status = .created ∧ replyBytes (.createBookCreated b) = .ok raw.body := by
  have ser : HttpServer.createBookResponse201Serialize b = .ok (.json (Lean.toJson b)) := by
    change (do
      let _ : Properties.BookBody ← Lean.fromJson? (Lean.toJson b)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson b)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson b))
    rw [book_json_roundtrip b pos fits]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .created (.ok [])
        (some <$> HttpServer.createBookResponse201Serialize b) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .created ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.createBookResponse201Serialize b) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem listWire (p : ListBooksInputPayload) (bs : List Properties.BookBody)
    (valid : ∀ b ∈ bs, 0 < b.id ∧ ¬ coverTooLong b.coverUrl) :
    ∃ raw, api.encode (.listBooks p) {response := .listBooksOk bs} = .ok raw ∧
      raw.line.status = .ok ∧ replyBytes (.listBooksOk bs) = .ok raw.body := by
  have ser : HttpServer.listBooksResponse200Serialize bs = .ok (.json (Lean.toJson bs)) := by
    change (do
      let _ : List Properties.BookBody ← Lean.fromJson? (Lean.toJson bs)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson bs)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson bs))
    rw [books_json_roundtrip bs valid]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .ok (.ok [])
        (some <$> HttpServer.listBooksResponse200Serialize bs) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .ok ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.listBooksResponse200Serialize bs) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem getWire (p : GetBookInputPayload) (b : Properties.BookBody) (pos : 0 < b.id)
    (fits : ¬ coverTooLong b.coverUrl) :
    ∃ raw, api.encode (.getBook p) {response := .getBookOk b} = .ok raw ∧
      raw.line.status = .ok ∧ replyBytes (.getBookOk b) = .ok raw.body := by
  have ser : HttpServer.getBookResponse200Serialize b = .ok (.json (Lean.toJson b)) := by
    change (do
      let _ : Properties.BookBody ← Lean.fromJson? (Lean.toJson b)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson b)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson b))
    rw [book_json_roundtrip b pos fits]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .ok (.ok [])
        (some <$> HttpServer.getBookResponse200Serialize b) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .ok ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.getBookResponse200Serialize b) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem updateWire (p : UpdateBookInputPayload) (b : Properties.BookBody) (pos : 0 < b.id)
    (fits : ¬ coverTooLong b.coverUrl) :
    ∃ raw, api.encode (.updateBook p) {response := .updateBookOk b} = .ok raw ∧
      raw.line.status = .ok ∧ replyBytes (.updateBookOk b) = .ok raw.body := by
  have ser : HttpServer.updateBookResponse200Serialize b = .ok (.json (Lean.toJson b)) := by
    change (do
      let _ : Properties.BookBody ← Lean.fromJson? (Lean.toJson b)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson b)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson b))
    rw [book_json_roundtrip b pos fits]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .ok (.ok [])
        (some <$> HttpServer.updateBookResponse200Serialize b) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .ok ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.updateBookResponse200Serialize b) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem transitions : Transition.Refines EndpointSpec api model := by
  refine ⟨rfl, ?_⟩
  rintro ⟨ctx, i⟩ s out t events ⟨hs, rfl, rfl, rfl⟩ _
  have ht := (valid_change i s hs).1
  have stateInv : State.invariant s := hs.1
  cases i with
  | health p => exact ⟨.healthNoContent, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, rfl, rfl⟩
  | createBook p =>
    by_cases tooLong : coverTooLong p.coverUrl
    · simp only [output, change, if_pos tooLong] at ht ⊢
      refine ⟨.createBookBadRequest, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, ?_⟩
      simp only [App.Api.Books.Create, if_pos tooLong]
      constructor <;> first | rfl | trivial
    · obtain ⟨raw, enc, status, wire⟩ :=
        createWire p ⟨s.nextId, p.title, p.coverUrl⟩ stateInv.1 tooLong
      simp only [output, change, if_neg tooLong] at ht ⊢
      refine ⟨_, raw, rfl, enc, status, wire, hs.1, ht, status, rfl, ?_⟩
      simp only [App.Api.Books.Create, if_neg tooLong]
      constructor <;> first | rfl | trivial
  | listBooks p =>
    let bs := s.books.map bookBody
    have valid : ∀ b ∈ bs, 0 < b.id ∧ ¬ coverTooLong b.coverUrl := by
      intro b mem
      obtain ⟨old, used, rfl⟩ := List.mem_map.mp mem
      exact ⟨(stateInv.2.2 old used).1, hs.2 old used⟩
    obtain ⟨raw, enc, status, wire⟩ := listWire p bs valid
    exact ⟨_, raw, rfl, enc, status, wire, hs.1, ht, status, rfl, rfl, rfl⟩
  | getBook p =>
    cases found : Spec.findBook s p.bookId with
    | none =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.getBookNotFound, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, rfl, ?_⟩
      rw [found]
      rfl
    | some b =>
      have present := List.mem_of_find?_eq_some found
      obtain ⟨raw, enc, status, wire⟩ :=
        getWire p (bookBody b) (stateInv.2.2 b present).1 (hs.2 b present)
      simp only [output, change, found] at ht ⊢
      refine ⟨_, raw, rfl, enc, status, wire, hs.1, ht, status, rfl, rfl, ?_⟩
      rw [found]
      rfl
  | updateBook p =>
    by_cases tooLong : coverTooLong p.coverUrl
    · simp only [output, change, if_pos tooLong] at ht ⊢
      refine ⟨.updateBookBadRequest, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, ?_⟩
      simp only [App.Api.Books.Update, if_pos tooLong]
      constructor <;> first | rfl | trivial
    · cases found : Spec.findBook s p.bookId with
      | none =>
        simp only [output, change, if_neg tooLong, found] at ht ⊢
        refine ⟨.updateBookNotFound, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, ?_⟩
        simp only [App.Api.Books.Update, if_neg tooLong, found]
        constructor <;> first | rfl | trivial
      | some b =>
        have pos := (stateInv.2.2 b (List.mem_of_find?_eq_some found)).1
        obtain ⟨raw, enc, status, wire⟩ := updateWire p ⟨b.id, p.title, p.coverUrl⟩ pos tooLong
        simp only [output, change, if_neg tooLong, found] at ht ⊢
        refine ⟨_, raw, rfl, enc, status, wire, hs.1, ht, status, rfl, ?_⟩
        simp only [App.Api.Books.Update, if_neg tooLong, found]
        constructor <;> first | rfl | trivial
  | deleteBook p =>
    cases found : Spec.findBook s p.bookId with
    | none =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.deleteBookNotFound, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, ?_⟩
      simp only [App.Api.Books.Delete, found]
      constructor <;> first | rfl | trivial
    | some b =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.deleteBookNoContent, _, rfl, rfl, rfl, rfl, hs.1, ht, rfl, rfl, ?_⟩
      simp only [App.Api.Books.Delete, found]
      constructor <;> first | rfl | trivial

def app : SharedApplication model where
  handle := handle
  correct := {
    serial := live.1
    reviewedInvariant := rfl
    transitions := transitions
    test_theorem := fun a _ => Nat.succ_pos a
    endpoints := model.certify api generators handle live.1 live.2
      (Transition.outputs EndpointSpec rfl transitions)
      (fun _ _ _ _ _ _ denied => False.elim (denied trivial))
      (fun _ _ h => h.1.1)
      (fun actor _ w h => ⟨⟨w, (storeProtocol_recover_iff (actor := actor)).mpr rfl⟩,
        fun _ e => ((storeProtocol_recover_iff (actor := actor)).mp e) ▸ h⟩) }
  failureStatus := fun _ _ => .internalServerError
  failureAllowed := by intro e _; cases e <;> exact ⟨rfl, trivial⟩
  properties := ⟨{}⟩

end Bookshelf
