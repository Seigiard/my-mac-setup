export function nextOrigins(previous, live, held = []) {
  const origins = {};

  for (const [id, place] of Object.entries(live)) {
    const remembered = previous[id];
    const current = place && { repo: place.repo, main: place.main, linked: place.linked };

    if (remembered?.repo && (!current || current.repo === remembered.repo)) {
      origins[id] = { repo: remembered.repo, main: remembered.main, linked: remembered.linked };
    } else if (current) origins[id] = current;
  }

  for (const id of held) {
    const remembered = previous[id];

    if (!(id in live) && remembered?.repo) {
      origins[id] = { repo: remembered.repo, main: remembered.main, linked: remembered.linked };
    }
  }

  return origins;
}
