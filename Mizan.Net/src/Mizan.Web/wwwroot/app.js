// Satır içi betik yok (CSP): data-print düğmesi sayfayı yazdırır.
document.addEventListener('click', (e) => {
    if (e.target instanceof Element && e.target.closest('[data-print]')) window.print();
});
