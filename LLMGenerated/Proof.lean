import LLMGenerated.Impl

namespace Bookshelf
open PddHttp.Generated PddHttp PddCore PddHttp.History
open SQLiteFormal PddPersistSQLite.Service

theorem decodeField_append (f tail : List Char) (fs : List (List Char))
    (h : decodeFields tail = some fs) :
    decodeFields (encodeField f ++ tail) = some (f :: fs) := by
  induction f with
  | nil => simp [encodeField, decodeFields, h]
  | cons c cs ih => simp [encodeField, decodeFields, ih]

theorem decodeFields_encode (fs : List (List Char)) :
    decodeFields (encodeFields fs) = some fs := by
  induction fs with
  | nil => rfl
  | cons f fs ih => exact decodeField_append f (encodeFields fs) fs ih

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

theorem decodeBooks_encode (bs : List State.Book) :
    decodeBooks (bookFields bs) = some bs := by
  induction bs with
  | nil => rfl
  | cons b bs ih =>
    cases b
    simp only [bookFields, decodeBooks, String.ofList_toList, decodeNat_field, ih]
    rfl

theorem utf8_roundtrip (s : String) : String.fromUTF8? s.toUTF8 = some s := by
  unfold String.fromUTF8?
  have h : s.toUTF8.IsValidUTF8 := s.isValidUTF8
  rw [dif_pos h]
  rfl

theorem decodeState_encode (s : Surface) : decodeState (encodeState s) = some s := by
  cases s
  simp only [decodeState, encodeState, utf8_roundtrip, Bind.bind, Option.bind,
    String.toList_ofList, decodeFields_encode, decodeNat_field,
    decodeBooks_encode]
  rfl

theorem initialInvariant : surfaceInvariant initialState := by
  change State.invariant initialState
  simp [initialState, State.invariant]

theorem ids_update (books : List State.Book) (id : Nat) (title : String) :
    (books.map (fun b => if b.id == id then { b with title := title } else b)).map (·.id) =
      books.map (·.id) := by
  induction books with
  | nil => rfl
  | cons b bs ih =>
    simp only [List.map_cons, ih]
    split <;> rfl

theorem invariant_change (i : Input) (s : Surface) (h : surfaceInvariant s) :
    surfaceInvariant (change i s).2 := by
  change State.invariant s at h
  rcases h with ⟨positive, unique, bounds⟩
  cases i with
  | health p | listBooks p => exact ⟨positive, unique, bounds⟩
  | createBook p =>
    change State.invariant { books := s.books ++ [{ id := s.nextId, title := p.title }], nextId := s.nextId + 1 }
    refine ⟨Nat.succ_pos _, ?_, ?_⟩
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
  | getBook p =>
    simp only [change]
    split <;> exact ⟨positive, unique, bounds⟩
  | updateBook p =>
    simp only [change]
    split
    · rename_i b found
      refine ⟨positive, ?_, ?_⟩
      · simpa only [ids_update] using unique
      · intro book mem
        obtain ⟨old, oldMem, rfl⟩ := List.mem_map.mp mem
        have hb := bounds old oldMem
        split <;> exact hb
    · exact ⟨positive, unique, bounds⟩
  | deleteBook p =>
    simp only [change]
    split
    · refine ⟨positive, unique.sublist (List.filter_sublist.map _), ?_⟩
      exact fun book mem => bounds book (List.mem_filter.mp mem).1
    · exact ⟨positive, unique, bounds⟩

def image (s : Surface) : DatabaseState :=
  { schema := ⟨[stateTable]⟩,
    tables := [(stateTable.name, ⟨stateTable, [snapshot s]⟩)] }

def represents (s : Surface) (w : DatabaseState) : Prop :=
  surfaceInvariant s ∧ (w = image s ∨ (w = PddPersistSQLite.emptyDatabase ∧ s = initialState))

abbrev model : Shared Input Surface Effect Properties.Reply where
  ops := storeProtocol.ops
  failed := storeProtocol.failed
  recover := storeProtocol.recover
  current := 0
  previous := Fin.elim0
  initial := fun w => ∃ s, represents s w
  represents := represents
  action := fun c s out t events =>
    surfaceInvariant s ∧ out = output c.input s ∧ t = (change c.input s).2 ∧ events = []
  invariant := surfaceInvariant
  authorized := fun _ _ => True

theorem startup : Spec.Startup model :=
  ⟨rfl, ⟨initialState, initialInvariant, .inr ⟨rfl, rfl⟩⟩,
    initialInvariant, .inr ⟨rfl, rfl⟩⟩

theorem snapshotTableValid (s : Surface) :
    TableStateWellFormed ⟨stateTable, [snapshot s]⟩ := by
  refine ⟨by simp [stateTable], ?_, ?_⟩
  · intro row mem
    cases List.mem_singleton.mp mem
    refine ⟨by simp [snapshot], ?_, ?_⟩
    · intro column mem
      cases List.mem_singleton.mp mem
      exact ⟨.blob (encodeState s), rfl, trivial, by simp⟩
    · intro cell mem
      cases List.mem_singleton.mp mem
      exact ⟨_, List.mem_singleton_self _, rfl⟩
  · intro column mem constrained
    cases List.mem_singleton.mp mem
    simp at constrained

theorem imageValid (s : Surface) : DatabaseStateWellFormed (image s) := by
  refine ⟨by simp [image], by simp [image], ?_, ?_, ?_⟩
  · intro sch mem
    cases List.mem_singleton.mp mem
    exact ⟨_, rfl, rfl, snapshotTableValid s⟩
  · intro n t mem
    simp only [image, List.mem_singleton, Prod.mk.injEq] at mem
    rcases mem with ⟨rfl, rfl⟩
    exact ⟨rfl, List.mem_singleton_self _, snapshotTableValid s⟩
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
    CanReturn (TransactionProgram.execute (insertState s)) blank (.changed 1) (image s) := by
  apply CanReturn.execute
  apply SuccessfulStatementStep.insertOk
  refine ⟨⟨stateTable, []⟩, snapshot s, rfl, by simp, ?_, rfl, rfl, rfl, imageValid s⟩
  intro assignment mem
  cases List.mem_singleton.mp mem
  trivial

theorem selectPath (s : Surface) :
    CanReturn (TransactionProgram.execute readState) (image s)
      (.selected ["snapshot"] [snapshot s]) (image s) := by
  apply CanReturn.execute
  exact SuccessfulStatementStep.selectOk _ _ _ _
    ⟨⟨stateTable, [snapshot s]⟩, rfl, by simp, by simp, by simp, rfl⟩

theorem updatePath (s t : Surface) :
    CanReturn (TransactionProgram.execute (updateState t)) (image s)
      (.changed 1) (image t) := by
  apply CanReturn.execute
  apply SuccessfulStatementStep.updateOk
  refine ⟨⟨stateTable, [snapshot s]⟩, [snapshot t], rfl, by simp, ?_, ?_, rfl, rfl, imageValid t⟩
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
    v = .changed 1 ∧ w = image s := by
  have h := execute_success h
  cases h with
  | insertOk _ _ _ _ effect =>
    obtain ⟨table, row, lookup, _, _, cells, after, changed, _⟩ := effect
    have eq : table = ⟨stateTable, []⟩ := Option.some.inj lookup.symm
    subst table
    have eq : (snapshot s).cells = row.cells := Except.ok.inj cells
    have same : row = snapshot s := by
      cases row
      exact congrArg Row.mk eq.symm
    subst row
    exact ⟨congrArg StatementResult.changed changed, after⟩

theorem select_unique (s : Surface) {v : StatementResult} {w : DatabaseState}
    (h : CanReturn (TransactionProgram.execute readState) (image s) v w) :
    v = .selected ["snapshot"] [snapshot s] ∧ w = image s := by
  have h := execute_success h
  cases h with
  | selectOk _ _ selected sound =>
    obtain ⟨table, lookup, _, _, _, rows⟩ := sound
    have eq : table = ⟨stateTable, [snapshot s]⟩ := Option.some.inj lookup.symm
    subst table
    have eq : selected = [snapshot s] := (Except.ok.inj rows).symm
    subst_vars
    exact ⟨rfl, rfl⟩

theorem update_unique (s t : Surface) {v : StatementResult} {w : DatabaseState}
    (h : CanReturn (TransactionProgram.execute (updateState t)) (image s) v w) :
    v = .changed 1 ∧ w = image t := by
  have h := execute_success h
  cases h with
  | updateOk _ _ _ changed effect =>
    obtain ⟨table, rows, lookup, _, _, _, computed, after, _⟩ := effect
    have eq : table = ⟨stateTable, [snapshot s]⟩ := Option.some.inj lookup.symm
    subst table
    have eq : ([snapshot t], 1) = (rows, _) := Except.ok.inj computed
    cases eq
    exact ⟨rfl, after⟩

theorem pure_unique {α : Type} {v result : α} {w t : DatabaseState}
    (h : CanReturn (.pure v) w result t) : result = v ∧ t = w := by
  obtain ⟨_, run⟩ := h
  cases run
  exact ⟨rfl, rfl⟩

theorem transaction_path (i : Input) (s : Surface) (w : DatabaseState)
    (h : represents s w) :
    CanReturn (transaction i) w (output i s) (image (change i s).2) := by
  rcases h.2 with rfl | ⟨rfl, rfl⟩
  · unfold transaction
    rw [CanReturn.bind_iff]
    refine ⟨_, _, schemaPath (image s), ?_⟩
    change CanReturn (do
      let observed ← TransactionProgram.execute readState
      match observed with
      | .selected ["snapshot"] [⟨[("snapshot", .blob data)]⟩] =>
        match decodeState data with
        | some st =>
          let _ ← TransactionProgram.execute (updateState (change i st).2)
          pure (output i st)
        | none => .abort malformed
      | _ => .abort malformed) (image s) (output i s) _
    rw [CanReturn.bind_iff]
    refine ⟨_, _, selectPath s, ?_⟩
    simp only [snapshot, decodeState_encode]
    rw [CanReturn.bind_iff]
    exact ⟨_, _, updatePath s (change i s).2, .pure _ _⟩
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
    out = output i s ∧ w' = image (change i s).2 := by
  rcases h.2 with rfl | ⟨rfl, rfl⟩
  · unfold transaction at run
    obtain ⟨_, _, first, rest⟩ := CanReturn.bind_iff.mp run
    obtain ⟨rfl, rfl⟩ := schema_unique first
    obtain ⟨_, _, read, rest⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨rfl, rfl⟩ := select_unique s read
    simp only [snapshot, decodeState_encode] at rest
    obtain ⟨_, _, write, tail⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨_, rfl⟩ := update_unique s _ write
    exact pure_unique tail
  · unfold transaction at run
    obtain ⟨_, _, first, rest⟩ := CanReturn.bind_iff.mp run
    obtain ⟨rfl, rfl⟩ := schema_unique first
    obtain ⟨_, _, create, rest⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨_, rfl⟩ := create_unique create
    obtain ⟨_, _, insert, tail⟩ := CanReturn.bind_iff.mp rest
    obtain ⟨_, rfl⟩ := insert_unique _ insert
    exact pure_unique tail

theorem committed_unique (i : Input) (s : Surface) (w : DatabaseState)
    (h : represents s w) {out : PddHttp.StatusSpec.Output Properties.Reply} {w' : DatabaseState}
    (run : Committed (command i) w out w') :
    out = output i s ∧ w' = image (change i s).2 := by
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
  · exact ⟨PddPersistSQLite.emptyDatabase, initialState, initialInvariant, .inr ⟨rfl, rfl⟩⟩
  · exact fun _ h => h
  · rintro c w ⟨s, hs⟩
    exact ⟨_, _, [], (storeProtocol_step_iff (ctx := c.context)).mpr ⟨(transaction_path c.input s w hs).committed .immediate, rfl⟩⟩
  · intro actor s w w' hs rec
    cases (storeProtocol_recover_iff (actor := actor)).mp rec
    exact hs
  · intro c s w out w' events hs step
    obtain ⟨run, rfl⟩ := (storeProtocol_step_iff (ctx := c.context)).mp step
    obtain ⟨rfl, rfl⟩ := committed_unique c.input s w hs run
    exact ⟨_, ⟨hs.1, rfl, rfl, rfl⟩, invariant_change c.input s hs.1, .inl rfl⟩
  · intro c s w w' events hs fail
    obtain ⟨rolled | ⟨out, run⟩, rfl⟩ := (storeProtocol_failed_iff (ctx := c.context)).mp fail
    · cases rolled
      exact .inl ⟨hs, rfl⟩
    · obtain ⟨rfl, rfl⟩ := committed_unique c.input s w hs run
      exact .inr ⟨_, _, ⟨hs.1, rfl, rfl, rfl⟩,
        invariant_change c.input s hs.1, .inl rfl⟩

theorem book_json_roundtrip (b : Properties.BookBody) (positive : 0 < b.id) :
    Lean.fromJson? (Lean.toJson b) = .ok b := by
  have idRead : (Properties.toJsonBookBody b).getObjVal? "id" = .ok (Lean.toJson b.id) := rfl
  have titleRead : (Properties.toJsonBookBody b).getObjVal? "title" = .ok (Lean.toJson b.title) := rfl
  have natRead : (Lean.fromJson? (Lean.toJson b.id) : Except String Nat) = .ok b.id := rfl
  have strRead : (Lean.fromJson? (Lean.toJson b.title) : Except String String) = .ok b.title := rfl
  have hn : ¬ b.id < 1 := by omega
  change Properties.fromJsonBookBody (Properties.toJsonBookBody b) = .ok b
  simp only [Properties.fromJsonBookBody, idRead, titleRead, natRead, strRead,
    Bind.bind, Except.bind, Pure.pure, Except.pure, if_neg hn]
  cases b
  rfl
theorem books_json_roundtrip (bs : List Properties.BookBody)
    (positive : ∀ b ∈ bs, 0 < b.id) :
    (Lean.fromJson? (Lean.toJson bs) : Except String (List Properties.BookBody)) = .ok bs := by
  have all : bs.mapM (fun b => (Lean.fromJson? (Lean.toJson b) : Except String Properties.BookBody)) = .ok bs := by
    induction bs with
    | nil => rfl
    | cons b bs ih =>
      rw [List.mapM_cons, book_json_roundtrip b (positive b List.mem_cons_self),
        ih (fun x mem => positive x (List.mem_cons_of_mem _ mem))]
      rfl
  change Except.map Array.toList ((bs.toArray.map Lean.toJson).mapM
    (fun j => (Lean.fromJson? j : Except String Properties.BookBody))) = .ok bs
  rw [Array.mapM_map, List.mapM_toArray]
  change Except.map Array.toList (List.toArray <$> bs.mapM (fun b => (Lean.fromJson? (Lean.toJson b) : Except String Properties.BookBody))) = .ok bs
  rw [all]
  rfl

theorem createWire (p : CreateBookInputPayload) (b : Properties.BookBody) (pos : 0 < b.id) :
    ∃ raw, api.encode (.createBook p) {response := .createBookCreated b} = .ok raw ∧
      raw.line.status = .created ∧ replyBytes (.createBookCreated b) = .ok raw.body := by
  have ser : HttpServer.createBookResponse201Serialize b = .ok (.json (Lean.toJson b)) := by
    change (do
      let _ : Properties.BookBody ← Lean.fromJson? (Lean.toJson b)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson b)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson b))
    rw [book_json_roundtrip b pos]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .created (.ok [])
        (some <$> HttpServer.createBookResponse201Serialize b) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .created ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.createBookResponse201Serialize b) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem listWire (p : ListBooksInputPayload) (bs : List Properties.BookBody)
    (pos : ∀ b ∈ bs, 0 < b.id) :
    ∃ raw, api.encode (.listBooks p) {response := .listBooksOk bs} = .ok raw ∧
      raw.line.status = .ok ∧ replyBytes (.listBooksOk bs) = .ok raw.body := by
  have ser : HttpServer.listBooksResponse200Serialize bs = .ok (.json (Lean.toJson bs)) := by
    change (do
      let _ : List Properties.BookBody ← Lean.fromJson? (Lean.toJson bs)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson bs)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson bs))
    rw [books_json_roundtrip bs pos]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .ok (.ok [])
        (some <$> HttpServer.listBooksResponse200Serialize bs) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .ok ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.listBooksResponse200Serialize bs) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem getWire (p : GetBookInputPayload) (b : Properties.BookBody) (pos : 0 < b.id) :
    ∃ raw, api.encode (.getBook p) {response := .getBookOk b} = .ok raw ∧
      raw.line.status = .ok ∧ replyBytes (.getBookOk b) = .ok raw.body := by
  have ser : HttpServer.getBookResponse200Serialize b = .ok (.json (Lean.toJson b)) := by
    change (do
      let _ : Properties.BookBody ← Lean.fromJson? (Lean.toJson b)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson b)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson b))
    rw [book_json_roundtrip b pos]
    rfl
  change ∃ raw, (do
      let plan ← PddHttpProfile.Json.ResponsePlan.checked .ok (.ok [])
        (some <$> HttpServer.getBookResponse200Serialize b) true
      plan.toHttpResponse) = .ok raw ∧ raw.line.status = .ok ∧
    (PddHttpProfile.Json.ResponseBody.toBytes <$> HttpServer.getBookResponse200Serialize b) = .ok raw.body
  rw [ser]
  exact ⟨_, rfl, rfl, rfl⟩

theorem updateWire (p : UpdateBookInputPayload) (b : Properties.BookBody) (pos : 0 < b.id) :
    ∃ raw, api.encode (.updateBook p) {response := .updateBookOk b} = .ok raw ∧
      raw.line.status = .ok ∧ replyBytes (.updateBookOk b) = .ok raw.body := by
  have ser : HttpServer.updateBookResponse200Serialize b = .ok (.json (Lean.toJson b)) := by
    change (do
      let _ : Properties.BookBody ← Lean.fromJson? (Lean.toJson b)
      pure (PddHttpProfile.Json.ResponseBody.json (Lean.toJson b)) : Except String PddHttpProfile.Json.ResponseBody) = .ok (.json (Lean.toJson b))
    rw [book_json_roundtrip b pos]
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
  have ht := invariant_change i s hs
  have stateInv : State.invariant s := hs
  cases i with
  | health p => exact ⟨.healthNoContent, _, rfl, rfl, rfl, rfl, hs, ht, rfl, rfl, rfl, rfl⟩
  | createBook p =>
    obtain ⟨raw, enc, status, wire⟩ := createWire p ⟨s.nextId, p.title⟩ stateInv.1
    exact ⟨_, raw, rfl, enc, status, wire, hs, ht, status, rfl, rfl, rfl⟩
  | listBooks p =>
    let bs : List Properties.BookBody := s.books.map fun b => {id := b.id, title := b.title}
    have pos : ∀ b ∈ bs, 0 < b.id := by
      intro b mem
      obtain ⟨old, used, rfl⟩ := List.mem_map.mp mem
      exact (stateInv.2.2 old used).1
    obtain ⟨raw, enc, status, wire⟩ := listWire p bs pos
    exact ⟨_, raw, rfl, enc, status, wire, hs, ht, status, rfl, rfl, rfl⟩
  | getBook p =>
    cases found : Spec.findBook s p.bookId with
    | none =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.getBookNotFound, _, rfl, rfl, rfl, rfl, hs, ht, rfl, rfl, rfl, ?_⟩
      rw [found]
      rfl
    | some b =>
      have pos := (stateInv.2.2 b (List.mem_of_find?_eq_some found)).1
      obtain ⟨raw, enc, status, wire⟩ := getWire p ⟨b.id, b.title⟩ pos
      simp only [output, change, found] at ht ⊢
      refine ⟨_, raw, rfl, enc, status, wire, hs, ht, status, rfl, rfl, ?_⟩
      rw [found]
      rfl
  | updateBook p =>
    cases found : Spec.findBook s p.bookId with
    | none =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.updateBookNotFound, _, rfl, rfl, rfl, rfl, hs, ht, rfl, rfl, ?_⟩
      simp only [App.Api.Books.Update, found]
      constructor <;> first | rfl | trivial
    | some b =>
      have pos := (stateInv.2.2 b (List.mem_of_find?_eq_some found)).1
      obtain ⟨raw, enc, status, wire⟩ := updateWire p ⟨b.id, p.title⟩ pos
      simp only [output, change, found] at ht ⊢
      refine ⟨_, raw, rfl, enc, status, wire, hs, ht, status, rfl, ?_⟩
      simp only [App.Api.Books.Update, found]
      constructor <;> first | rfl | trivial
  | deleteBook p =>
    cases found : Spec.findBook s p.bookId with
    | none =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.deleteBookNotFound, _, rfl, rfl, rfl, rfl, hs, ht, rfl, rfl, ?_⟩
      simp only [App.Api.Books.Delete, found]
      constructor <;> first | rfl | trivial
    | some b =>
      simp only [output, change, found] at ht ⊢
      refine ⟨.deleteBookNoContent, _, rfl, rfl, rfl, rfl, hs, ht, rfl, rfl, ?_⟩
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
      (fun _ _ h => h.1)
      (fun actor _ w h => ⟨⟨w, (storeProtocol_recover_iff (actor := actor)).mpr rfl⟩,
        fun _ e => ((storeProtocol_recover_iff (actor := actor)).mp e) ▸ h⟩) }
  failureStatus := fun _ _ => .internalServerError
  failureAllowed := by intro e _; cases e <;> exact ⟨rfl, trivial⟩
  properties := ⟨{}⟩

end Bookshelf
