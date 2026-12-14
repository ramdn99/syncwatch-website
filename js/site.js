// Copy buttons: <button class="copy" data-copy="ID"> copies the text of #ID and says so in the
// status element right after it.
for (const button of document.querySelectorAll('button[data-copy]')) {
  button.addEventListener('click', async () => {
    const source = document.getElementById(button.dataset.copy);
    const status = button.nextElementSibling;
    if (!source) return;
    try {
      await navigator.clipboard.writeText(source.textContent.trim());
      if (status) status.textContent = 'Copied';
    } catch {
      if (status) status.textContent = 'Select the text and copy it';
    }
    if (status) setTimeout(() => { status.textContent = ''; }, 2500);
  });
}

// Screenshots open full size in a modal <dialog> (Esc, the Close button or a click outside
// closes it, and focus goes back to the screenshot). Without script, the link opens the PNG.
const links = document.querySelectorAll('a.full');
if (links.length && typeof HTMLDialogElement === 'function') {
  const dialog = document.createElement('dialog');
  dialog.className = 'lightbox';
  dialog.setAttribute('aria-label', 'Screenshot, full size');
  const big = document.createElement('img');
  big.width = 1600;
  big.height = 1037;
  big.decoding = 'async';
  const bar = document.createElement('div');
  bar.className = 'lightbox-bar';
  const caption = document.createElement('p');
  const close = document.createElement('button');
  close.type = 'button';
  close.className = 'lightbox-close';
  close.textContent = 'Close';
  bar.append(caption, close);
  dialog.append(big, bar);
  document.body.append(dialog);

  let opener = null;
  close.addEventListener('click', () => dialog.close());
  dialog.addEventListener('click', (event) => { if (event.target === dialog) dialog.close(); });
  dialog.addEventListener('close', () => { big.removeAttribute('src'); opener?.focus(); });

  for (const link of links) {
    link.addEventListener('click', (event) => {
      if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
      event.preventDefault();
      const thumb = link.querySelector('img');
      // Same format the browser already chose for the thumbnail (AVIF, WebP or PNG), full size.
      const chosen = thumb?.currentSrc || link.href;
      const ext = chosen.slice(chosen.lastIndexOf('.'));
      big.src = link.href.replace(/\.png$/, ext);
      big.alt = thumb?.alt ?? '';
      caption.textContent = link.closest('figure')?.querySelector('figcaption')?.textContent.trim() ?? '';
      opener = link;
      dialog.showModal();
      close.focus();
    });
  }
}
