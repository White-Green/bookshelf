<script lang="ts">
  import BookOpen from '@lucide/svelte/icons/book-open'
  import { isCoverUrl } from './books'

  let { title, url }: { title: string; url?: string } = $props()
  let failed = $state('')
  const colors = ['#44645a', '#8f503c', '#425773', '#826440', '#685366']
  const color = $derived(colors[(title.charCodeAt(0) || 0) % colors.length])
</script>

<span class="cover" aria-hidden="true">
  {#if url && url !== failed && isCoverUrl(url)}
    <img src={url} alt="" referrerpolicy="no-referrer" loading="lazy"
      onerror={(event) => failed = event.currentTarget.getAttribute('src') ?? ''} />
  {:else}
    <span class="cloth" style:background-color={color}>
      <BookOpen size="23%" strokeWidth={1.25} />
      <span>{title || 'タイトル'}</span>
    </span>
  {/if}
</span>

<style>
  .cover {
    display: block;
    width: 100%;
    aspect-ratio: 2 / 3;
    container-type: inline-size;
    position: relative;
    border-radius: 2% 3.5% 3.5% 2% / 2%;
    overflow: hidden;
    background: #e9e4db;
    box-shadow: 1px 2px 3px #38251425, 4px 7px 12px -4px #3c2d1c35;
  }
  img, .cloth {
    display: block;
    width: 100%;
    height: 100%;
    object-fit: cover;
  }
  .cover::after {
    content: '';
    position: absolute;
    inset: 0;
    background: linear-gradient(90deg, #0002, #fff2 1.6%, #0002 4%, #fff1 5.4%, transparent 8%);
    box-shadow: inset 0 0 0 1px #24170e12;
    border-radius: inherit;
  }
  .cloth {
    display: flex;
    flex-direction: column;
    justify-content: center;
    align-items: center;
    gap: 10cqi;
    padding: 14% 16%;
    color: #fff4db;
    font: bold 11cqi/1.55 var(--serif);
    text-align: center;
    outline: 1px solid #f4d8a988;
    outline-offset: -9cqi;
    background-image: repeating-linear-gradient(0deg, #00000008 0 1px, transparent 1px 3px);
  }
  .cloth span {
    overflow-wrap: anywhere;
    display: -webkit-box;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 4;
    line-clamp: 4;
    overflow: hidden;
  }
</style>
