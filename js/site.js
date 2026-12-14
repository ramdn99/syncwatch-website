// Copy buttons: <button class="copy" data-copy="ID"> copies the text of #ID and says so in the
// status element right after it. Nothing else on the site needs script.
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
