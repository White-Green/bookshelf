-- <: spec_recommendedは標準的に必要とされるであろう定理群 条件を限定できるなら削減できるよう、 エンドポイント群->定理群 みたいな生成ができるようにしておく(recommendedはその一つ)
PddHttp.include_openapi_spec Bookshelf.Config.http_config PddHttp.spec_recommended

-- <: 必要であれば定理の主張をこの下に書く
-- <: こんな感じで主張だけ
theorem test_theorem (a : Nat) a > 0 => a + 1 > 0
-- <: 主張だけをここに書いて実際の証明はLLMGenerated/以下に置くことはleanの標準機能でできるのか？それともコード生成が要るか？
