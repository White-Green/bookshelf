<script lang="ts">
  import { onMount } from 'svelte'
  import Trash2 from '@lucide/svelte/icons/trash-2'
  import X from '@lucide/svelte/icons/x'
  import { deleteBook, isCoverUrl, saveBook, type Book } from './books'
  import Cover from './Cover.svelte'

  interface Props {
    book: Book | null
    onclose: () => void
    onsave: (item: Book) => void
    ondelete: (item: Book) => void
  }

  let { book, onclose, onsave, ondelete }: Props = $props()
  let dialog: HTMLDialogElement
  let titleField = $state<HTMLInputElement>()
  let title = $state('')
  let url = $state('')
  let removing = $state(false)
  let pending = $state(false)
  let error = $state('')
  const invalidUrl = $derived(url.trim() !== '' && !isCoverUrl(url.trim()))

  onMount(() => {
    title = book?.title ?? ''
    url = book?.coverUrl ?? ''
    dialog.showModal()
    titleField?.focus()
  })

  async function submit(event: SubmitEvent) {
    event.preventDefault()
    if (pending) return
    error = ''
    pending = true
    try {
      if (removing && book) {
        await deleteBook(book.id)
        ondelete(book)
      } else {
        const updated = await saveBook({ title: title.trim(), coverUrl: url.trim() || undefined }, book?.id)
        onsave(updated)
      }
      dialog.close()
    } catch (cause) {
      error = cause instanceof Error && !(cause instanceof TypeError)
        ? cause.message : '通信に失敗しました。もう一度お試しください。'
    } finally {
      pending = false
    }
  }
</script>

<dialog bind:this={dialog} aria-labelledby="dialog-title" {onclose}
  oncancel={(e) => { if (pending) e.preventDefault() }}>
  <form onsubmit={submit}>
    <div class="dialog-heading">
      <h2 id="dialog-title">{removing ? '本を削除' : book ? '本を編集' : '本を追加'}</h2>
      <button type="button" class="icon" aria-label="閉じる" disabled={pending} onclick={() => dialog.close()}>
        <X size={21} />
      </button>
    </div>
    {#if removing && book}
      <p>「{book.title}」を本棚から削除しますか？<br />この操作は取り消せません。</p>
    {:else}
      <div class="editor">
        <div class="preview"><Cover title={title.trim()} url={url.trim()} /></div>
        <div class="fields">
          <label>タイトル
            <input type="text" required bind:this={titleField} bind:value={title} disabled={pending}
              placeholder="本のタイトル" />
          </label>
          <label>表紙画像のURL <small>任意</small>
            <input type="url" bind:value={url} placeholder="https://…" disabled={pending}
              aria-invalid={invalidUrl} />
          </label>
          {#if invalidUrl}
            <small class="error">http または https のURLを入力してください。</small>
          {:else if book?.coverUrl}
            <small>空欄にすると表紙を外せます。</small>
          {/if}
        </div>
      </div>
    {/if}
    {#if error}<p class="error" role="alert">{error}</p>{/if}
    <div class="actions">
      {#if book && !removing}
        <button type="button" class="remove" disabled={pending} onclick={() => { removing = true; error = '' }}>
          <Trash2 size={16} />削除
        </button>
      {/if}
      <button type="button" class="secondary" disabled={pending}
        onclick={() => { if (removing) { removing = false; error = '' } else dialog.close() }}>
        キャンセル
      </button>
      <button class={['primary', { danger: removing }]} disabled={pending || (!removing && (!title.trim() || invalidUrl))}>
        {pending ? '処理中…' : removing ? '削除する' : book ? '保存する' : '追加する'}
      </button>
    </div>
  </form>
</dialog>

<style>
  dialog {
    width: min(510px, 94%);
    padding: 26px 30px 28px;
    border: 0;
    border-radius: 18px;
    color: inherit;
    box-shadow: 0 20px 80px #27180933;
  }
  dialog::backdrop { background: #1f190f63; }
  .dialog-heading, .actions, .editor { display: flex; align-items: center; }
  .dialog-heading { justify-content: space-between; margin-bottom: 24px; }
  h2 { margin: 0; font: bold 23px var(--serif); }
  .editor { gap: 26px; }
  .preview { width: 105px; }
  .fields { flex: 1; min-width: 0; }
  label { display: block; font-size: 14px; font-weight: 600; }
  label + label { margin-top: 18px; }
  input { width: 100%; margin-top: 7px; font-size: 16px; font-weight: 400; }
  small { display: inline-block; font-size: 12px; color: var(--muted); font-weight: 400; }
  .fields > small { margin-top: 6px; }
  p { overflow-wrap: anywhere; line-height: 1.9; }
  .actions { gap: 10px; margin-top: 28px; justify-content: flex-end; }
  .remove { color: #ac3924; margin-right: auto; }
  .danger { background: #ac3924; }
  @media (max-width: 500px) {
    dialog { padding: 20px; }
    .editor { flex-direction: column; gap: 18px; }
    .preview { width: 82px; }
    .fields { width: 100%; }
    .actions { gap: 7px; font-size: 13px; }
    .actions button { padding-inline: 10px; }
    .actions .remove { padding: 0; }
  }
</style>
