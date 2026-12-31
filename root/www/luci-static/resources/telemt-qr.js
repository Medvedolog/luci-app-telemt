(function () {
    'use strict';
    if (window.telemtQR) return;
    window.telemtQR = function (url) {
        const dialog = document.createElement('dialog');
        dialog.setAttribute('aria-label', 'Telemt QR');
        dialog.style.cssText = 'border:0;border-radius:10px;padding:16px;background:white;color:black';
        const img = document.createElement('img');
        img.alt = 'Telemt QR';
        img.style.cssText = 'display:block;width:min(75vw,55vh,360px);height:auto';
        const status = document.createElement('p');
        status.textContent = 'Generating QR…';
        img.onload = () => status.remove();
        img.onerror = () => { img.remove(); status.textContent = 'QR unavailable. Check qrencode SVG support and the saved profile.'; };
        const close = document.createElement('button');
        close.type = 'button';
        close.className = 'cbi-button cbi-button-reset';
        close.textContent = 'Close';
        close.onclick = () => dialog.close();
        dialog.onclick = e => { if (e.target === dialog) dialog.close(); };
        dialog.onclose = () => dialog.remove();
        dialog.append(img, status, close);
        document.body.appendChild(dialog);
        dialog.showModal();
        img.src = url;
    };
    document.addEventListener('click', function (e) {
        const button = e.target.closest('[data-telemt-qr]');
        if (button) window.telemtQR(button.dataset.telemtQr);
    });
})();
