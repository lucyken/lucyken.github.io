// Lightbox for linked images, built on the native <dialog> element.
(() => {
  const links = document.querySelectorAll(
    '.content a[href$=".jpg" i], .content a[href$=".jpeg" i], .content a[href$=".png" i], .content a[href$=".gif" i], .content a[href$=".webp" i]'
  );
  if (!links.length || !window.HTMLDialogElement) return;

  const dialog = document.createElement('dialog');
  dialog.className = 'lightbox';
  dialog.setAttribute('aria-label', 'Image preview');
  const image = document.createElement('img');
  image.alt = '';
  dialog.append(image);
  document.body.append(dialog);

  // Click anywhere (image or backdrop) to close; Esc is handled natively.
  dialog.addEventListener('click', () => dialog.close());

  links.forEach((link) => {
    link.addEventListener('click', (event) => {
      if (event.metaKey || event.ctrlKey || event.shiftKey || event.button !== 0) return;
      event.preventDefault();
      image.src = link.href;
      image.alt = link.querySelector('img')?.alt ?? '';
      dialog.showModal();
    });
  });
})();
