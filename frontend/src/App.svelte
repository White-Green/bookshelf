<script lang="ts">
  import { onMount } from 'svelte'
  import Search from '@lucide/svelte/icons/search'
  import Plus from '@lucide/svelte/icons/plus'
  import LayoutGrid from '@lucide/svelte/icons/layout-grid'
  import List from '@lucide/svelte/icons/list'
  import ChevronDown from '@lucide/svelte/icons/chevron-down'
  import ArrowDownWideNarrow from '@lucide/svelte/icons/arrow-down-wide-narrow'
  import Ellipsis from '@lucide/svelte/icons/ellipsis'
  import LibraryBig from '@lucide/svelte/icons/library-big'
  import { listBooks, type Book } from './books'
  import BookDialog from './BookDialog.svelte'
  import Cover from './Cover.svelte'
  import logo from './logo.svg'

  let books = $state<Book[]>([])
  let loading = $state(true)
  let failed = $state(false)
  let query = $state('')
  let sort = $state('new')
  let grid = $state(true)
  let editor = $state<{ book: Book | null } | null>(null)
  let searchField: HTMLInputElement

  const normalize = (s: string) => s.normalize('NFKC').toLowerCase()
  const visible = $derived.by(() => {
    const needle = normalize(query.trim())
    const matches = books.filter(b => normalize(b.title).includes(needle))
    if (sort === 'title') return matches.sort((a, b) => a.title.localeCompare(b.title, 'ja'))
    return sort === 'new' ? matches.reverse() : matches
  })

  async function load() {
    loading = true
    failed = false
    try {
      books = await listBooks()
    } catch {
      failed = true
    } finally {
      loading = false
    }
  }

  onMount(load)

  function saved(book: Book) {
    if (editor?.book) {
      books = books.map(b => b.id === book.id ? book : b)
    } else {
      books.push(book)
      query = ''
    }
  }

  function shortcut(event: KeyboardEvent) {
    if (event.key !== '/' || editor || event.target === searchField || event.ctrlKey || event.metaKey) return
    event.preventDefault()
    searchField.focus()
  }
</script>

<svelte:window onkeydown={shortcut} />

<header>
  <div class="bar wrap">
    <div class="brand">
      <img src={logo} width="35" height="32" alt="" />Bookshelf
      {#if import.meta.env.MODE === 'demo'}
        <span class="demo" title="再起動するとサンプルの本棚に戻ります">デモ</span>
      {/if}
    </div>
    <div class="search">
      <Search size={18} />
      <input type="search" bind:this={searchField} bind:value={query} placeholder="タイトルで検索" aria-label="タイトルで検索" />
      {#if !query}<kbd>/</kbd>{/if}
    </div>
    <button class="primary add" disabled={loading || failed} onclick={() => editor = { book: null }}>
      <Plus size={19} />本を追加
    </button>
  </div>
</header>

<main class="wrap">
  <div class="toolbar">
    <h1>わたしの本棚</h1>
    {#if !loading && !failed}
      <span class="count" aria-live="polite">{visible.length} 冊</span>
    {/if}
    <div class="controls">
      <div class="sort">
        <ArrowDownWideNarrow size={17} />
        <select aria-label="並べ替え" bind:value={sort}>
          <option value="new">登録日が新しい順</option>
          <option value="old">登録日が古い順</option>
          <option value="title">タイトル順</option>
        </select>
        <ChevronDown size={15} />
      </div>
      <div class="switch">
        <button class="icon" aria-label="本棚表示" title="本棚表示" aria-pressed={grid} onclick={() => grid = true}>
          <LayoutGrid size={18} />
        </button>
        <button class="icon" aria-label="リスト表示" title="リスト表示" aria-pressed={!grid} onclick={() => grid = false}>
          <List size={19} />
        </button>
      </div>
    </div>
  </div>

  {#if loading}
    <p class="notice" role="status">読み込み中…</p>
  {:else if failed}
    <div class="notice" role="alert">
      <p>本棚を読み込めませんでした。</p>
      <button class="secondary" onclick={load}>再読み込み</button>
    </div>
  {:else if !books.length}
    <div class="notice">
      <LibraryBig size={56} strokeWidth={1.3} />
      <h2>本棚は空です</h2>
      <button class="primary" onclick={() => editor = { book: null }}><Plus size={18} />最初の本を追加</button>
    </div>
  {:else if !visible.length}
    <div class="notice" role="status">
      <Search size={34} />
      <p>一致する本がありません。</p>
      <button class="secondary" onclick={() => query = ''}>検索をクリア</button>
    </div>
  {:else}
    <ul class={grid ? 'grid' : 'list'}>
      {#each visible as book (book.id)}
        <li>
          <button class="book" onclick={() => editor = { book }} aria-label={`${book.title}を編集`}>
            <span class="jacket"><Cover title={book.title} url={book.coverUrl} /></span>
            <span class="caption">
              <span class="title" title={book.title}>{book.title}</span>
              <Ellipsis size={18} />
            </span>
          </button>
        </li>
      {/each}
    </ul>
  {/if}
</main>

{#if editor}
  <BookDialog book={editor.book} onclose={() => editor = null} onsave={saved}
    ondelete={(removed) => books = books.filter(book => book.id !== removed.id)} />
{/if}
