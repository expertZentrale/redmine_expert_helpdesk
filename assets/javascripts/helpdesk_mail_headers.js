/*
 * "Mail headers" links on the ticket page (info bar and incoming journals): opens
 * the header block of that mail in a dialog instead of leaving the ticket. The
 * link keeps its href, so a middle click or "open in new tab" shows the same
 * content as a page of its own - and this script drives the copy button there
 * as well.
 *
 * Labels come from data attributes on the link (data-loading, data-close), set
 * server-side, so nothing here needs a translation.
 */
(function () {
  'use strict';

  if (window.hdMailHeadersBound) { return; }
  window.hdMailHeadersBound = true;

  var dialog = null;
  var body = null;
  var pending = 0;

  function ensureDialog(closeLabel) {
    if (dialog) { return; }
    dialog = document.createElement('dialog');
    dialog.className = 'hd-mail-headers-dialog';

    var close = document.createElement('button');
    close.type = 'button';
    close.className = 'hd-mail-headers-close';
    close.title = closeLabel;
    close.setAttribute('aria-label', closeLabel);
    close.textContent = '×';
    close.addEventListener('click', function () { dialog.close(); });
    dialog.appendChild(close);

    body = document.createElement('div');
    body.className = 'hd-mail-headers-body';
    dialog.appendChild(body);

    // A click on the backdrop reaches the dialog element itself; the dialog has
    // no padding of its own, so a click inside always lands on a child.
    dialog.addEventListener('click', function (event) {
      if (event.target === dialog) { dialog.close(); }
    });
    document.body.appendChild(dialog);
  }

  function open(link) {
    ensureDialog(link.getAttribute('data-close') || '');
    body.textContent = link.getAttribute('data-loading') || '';
    if (!dialog.open) { dialog.showModal(); }

    // Only the last click counts when an agent opens two mails in a row.
    var ticket = ++pending;
    fetch(link.href, {
      credentials: 'same-origin',
      headers: { 'X-Requested-With': 'XMLHttpRequest', 'Accept': 'text/html' }
    }).then(function (response) {
      return response.text();
    }).then(function (html) {
      if (ticket !== pending) { return; }
      // Errors come back as Redmine's error fragment and are shown as such. An
      // empty answer is a lapsed session (401): open the page itself, which
      // leads through the login.
      if (!html.trim()) { window.location.href = link.href; return; }
      body.innerHTML = html;
    }).catch(function () {
      if (ticket === pending) { window.location.href = link.href; }
    });
  }

  // navigator.clipboard requires a secure context, which an internal Redmine
  // served over plain http does not have - so fall back to the selection trick.
  function copyText(text) {
    if (navigator.clipboard && window.isSecureContext) {
      return navigator.clipboard.writeText(text);
    }
    return new Promise(function (resolve, reject) {
      var area = document.createElement('textarea');
      area.value = text;
      area.setAttribute('readonly', '');
      area.style.position = 'fixed';
      area.style.top = '-1000px';
      (dialog && dialog.open ? dialog : document.body).appendChild(area);
      area.select();
      var ok = false;
      try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
      area.parentNode.removeChild(area);
      if (ok) { resolve(); } else { reject(new Error('copy unavailable')); }
    });
  }

  function copy(button) {
    var box = button.closest('.hd-mail-headers');
    var pre = box && box.querySelector('.hd-mail-headers-text');
    if (!pre) { return; }
    copyText(pre.textContent).then(function () {
      if (!button.hasAttribute('data-label')) {
        button.setAttribute('data-label', button.textContent);
      }
      button.textContent = button.getAttribute('data-copied') || button.textContent;
      setTimeout(function () { button.textContent = button.getAttribute('data-label'); }, 2000);
    }).catch(function () {
      // Cannot copy: select the text instead so Ctrl+C does it.
      var range = document.createRange();
      range.selectNodeContents(pre);
      var selection = window.getSelection();
      selection.removeAllRanges();
      selection.addRange(range);
    });
  }

  // Overview, route, all headers: one panel at a time, in the dialog and on
  // the page of its own alike.
  function showTab(tab) {
    var box = tab.closest('.hd-mail-headers');
    if (!box) { return; }
    var name = tab.getAttribute('data-tab');
    box.querySelectorAll('.hd-mail-headers-tabs [data-tab]').forEach(function (other) {
      var selected = other === tab;
      other.classList.toggle('selected', selected);
      other.setAttribute('aria-selected', selected ? 'true' : 'false');
    });
    box.querySelectorAll('.hd-mail-headers-tab').forEach(function (panel) {
      panel.hidden = panel.getAttribute('data-tab') !== name;
    });
  }

  document.addEventListener('click', function (event) {
    var target = event.target;
    if (!target || !target.closest) { return; }

    var link = target.closest('a.hd-mail-headers-link');
    if (link) {
      // New tab, new window, download: leave those to the browser.
      if (event.button !== 0 || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) { return; }
      if (!window.fetch || typeof window.HTMLDialogElement === 'undefined') { return; }
      event.preventDefault();
      open(link);
      return;
    }

    var tab = target.closest('.hd-mail-headers-tabs [data-tab]');
    if (tab) { showTab(tab); return; }

    var button = target.closest('button.hd-mail-headers-copy');
    if (button) { copy(button); }
  });
})();
