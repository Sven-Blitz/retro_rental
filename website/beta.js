(() => {
  const form = document.getElementById('beta-form');
  if (!form) return;
  const field = id => document.getElementById(id);
  form.addEventListener('submit', event => {
    event.preventDefault();
    if (!form.reportValidity()) return;
    const body = [
      'Hello Blitz Media Productions,',
      '',
      'I would like to volunteer for the Retro Rentals beta.',
      'Google Play email: ' + field('tester-email').value.trim(),
      'Platform: ' + field('platform').value,
      'Device model: ' + (field('model').value.trim() || 'Not specified'),
      'Plex access: ' + field('plex').value,
      '',
      'I agree to be contacted about beta testing. I understand this is not yet Google Play enrollment.',
      'Thank you!'
    ].join('\n');
    field('prepared-email').value = body;
    field('email-fallback').hidden = false;
    field('copy-status').textContent = '';
    window.location.href = 'mailto:retrorentals.app.support@gmail.com?subject=' + encodeURIComponent('Retro Rentals beta signup') + '&body=' + encodeURIComponent(body);
  });
  field('copy-email').addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText(field('prepared-email').value);
      field('copy-status').textContent = 'Message copied. Paste it into an email and send it to our support inbox.';
    } catch (_) {
      field('prepared-email').focus();
      field('prepared-email').select();
      field('copy-status').textContent = 'Select and copy the message manually.';
    }
  });
})();
