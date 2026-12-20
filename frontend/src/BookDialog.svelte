<script lang="ts">
  import { onMount } from 'svelte'
  import ImagePlus from '@lucide/svelte/icons/image-plus'
  import Trash2 from '@lucide/svelte/icons/trash-2'
  import X from '@lucide/svelte/icons/x'
  import { deleteBook, saveBook, type Book } from './books'
  import { imageTypes, isCoverUrl, isUploadedCover, prepareCover } from './cover'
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
  let picker = $state<HTMLInputElement>()
  let title = $state('')
  let url = $state('')
  let removing = $state(false)
  let pending = $state(false)
  let reading = $state(false)
  let error = $state('')
  const uploaded = $derived(isUploadedCover(url))
  const invalidUrl = $derived(url.trim() !== '' && !isCoverUrl(url.trim()))

  onMount(() => {
    title = book?.title ?? ''
    url = book?.coverUrl ?? ''
    dialog.showModal()
    titleField?.focus()
  })

  async function selectFile(input: HTMLInputElement) {
    const file = input.files?.[0]
    if (!file) return
    input.value = ''
    error = ''
    reading = true
    try {
      url = await prepareCover(file)
    } catch (cause) {
      error = cause instanceof Error && !(cause instanceof DOMException)
        ? cause.message : '画像を読み込めませんでした。別のファイルを選択してください。'
    } finally {
      reading = false
    }
  }

  async function submit(event: SubmitEvent) {
    event.preventDefault()
    if (pending || reading) return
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
          <fieldset disabled={pending || reading}>
            <legend>表紙画像 <small>任意</small></legend>
            <input hidden type="file" bind:this={picker} accept={imageTypes.join(',')}
              aria-label="表紙画像のファイル" onchange={(e) => selectFile(e.currentTarget)} />
            <div class="file-actions">
              <button type="button" class="secondary" onclick={() => picker?.click()}>
                <ImagePlus size={17} />{reading ? '変換中…' : uploaded ? '画像を変更' : '画像を選択'}
              </button>
              {#if url}
                <button type="button" class="clear" onclick={() => { url = ''; error = '' }}>表紙を外す</button>
              {/if}
            </div>
            <small>JPEG・PNG・WebP、10 MiB まで</small>
            {#if !uploaded}
              <input type="url" aria-label="表紙画像のURL" bind:value={url}
                placeholder="または画像のURLを入力" aria-invalid={invalidUrl} />
              {#if invalidUrl}
                <small class="error">http または https のURLを入力してください。</small>
              {/if}
            {/if}
          </fieldset>
        </div>
      </div>
    {/if}
    {#if error}<p class="error" role="alert">{error}</p>{/if}
    <div class="actions">
      {#if book && !removing}
        <button type="button" class="remove" disabled={pending || reading} onclick={() => { removing = true; error = '' }}>
          <Trash2 size={16} />削除
        </button>
      {/if}
      <button type="button" class="secondary" disabled={pending}
        onclick={() => { if (removing) { removing = false; error = '' } else dialog.close() }}>
        キャンセル
      </button>
      <button class={['primary', { danger: removing }]} disabled={pending || reading || (!removing && (!title.trim() || invalidUrl))}>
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
  label, legend { display: block; padding: 0; font-size: 14px; font-weight: 600; }
  fieldset { border: 0; margin: 18px 0 0; padding: 0; min-width: 0; }
  .file-actions { display: flex; gap: 14px; align-items: center; margin-top: 7px; font-size: 14px; }
  .file-actions .secondary { padding-inline: 14px; }
  .clear { color: var(--accent); font-size: 13px; }
  input { width: 100%; margin-top: 7px; font-size: 16px; font-weight: 400; }
  small { display: inline-block; font-size: 12px; color: var(--muted); font-weight: 400; }
  fieldset > small { margin-top: 6px; }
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
