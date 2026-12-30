// The permanent download links remain usable if GitHub's API is unavailable.
(async () => {
  const label = document.getElementById('release-label');
  if (!label) return;
  try {
    const response = await fetch('https://api.github.com/repos/Sven-Blitz/retro_rental/releases/latest', {headers: {'Accept':'application/vnd.github+json'}});
    if (!response.ok) return;
    const release = await response.json();
    if (typeof release.tag_name === 'string' && /^v[0-9]+\.[0-9]+\.[0-9]+$/.test(release.tag_name)) label.textContent = release.tag_name + ' · signed APK';
  } catch (_) { /* Keep the permanent fallback. */ }
})();
