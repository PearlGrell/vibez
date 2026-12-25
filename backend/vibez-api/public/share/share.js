// Share links look like /album/<id>. Hand them to the app, and show what was shared meanwhile.
(() => {
  const $ = (id) => document.getElementById(id);
  const match = location.pathname.match(/^\/(song|album|artist|playlist|room|user)\/([\w~-]+)\/?$/);
  const android = /Android/i.test(navigator.userAgent);

  if (!android) $('hint').textContent = 'Vibez is an Android app. Open this link on your Android phone to listen.';
  if (!match) {
    $('kind').textContent = 'Vibez';
    $('title').textContent = 'Music is better together';
    $('detail').textContent = 'Join live rooms, pick the next song and listen in sync with friends.';
    return;
  }

  const [, type, id] = match;
  const appLink = `vibez://open/${type}/${id}`;
  $('open').href = appLink;

  const kinds = { song: 'Song', album: 'Album', artist: 'Artist', playlist: 'Playlist', room: 'Listening room', user: 'Profile' };
  $('kind').textContent = kinds[type];
  $('title').textContent = {
    song: 'A song for you', album: 'An album for you', artist: 'An artist for you', playlist: 'A playlist for you',
    room: 'You’re invited to a room', user: 'A listener on Vibez',
  }[type];

  const show = ({ title, detail, image, tags, initial }) => {
    if (title) {
      $('title').textContent = title;
      document.title = `${title} on Vibez`;
    }
    if (detail) $('detail').textContent = detail;
    if (tags?.length) {
      $('tags').replaceChildren(...tags.slice(0, 5).map((tag) => Object.assign(document.createElement('li'), { textContent: tag })));
      $('tags').hidden = false;
    }
    if (initial) {
      document.querySelector('.bars').hidden = true;
      $('initial').textContent = initial;
      $('initial').hidden = false;
    }
    if (image?.startsWith('https://')) {
      const art = $('art');
      art.onload = () => {
        art.hidden = false;
        $('glow').style.backgroundImage = `url("${encodeURI(image)}")`;
      };
      art.src = image;
    }
  };

  const get = async (path) => {
    const res = await fetch(`/api/${path}`);
    if (!res.ok) throw new Error(res.status);
    return res.json();
  };

  const load = {
    song: async () => {
      const s = await get(`songs/${id}`);
      show({ title: s.title, image: s.thumbnail, detail: s.artists?.map((x) => x.name).join(', ') });
    },
    album: async () => {
      const a = await get(`albums/${id}`);
      show({ title: a.title, image: a.thumbnail, detail: [a.artists?.map((x) => x.name).join(', '), a.year].filter(Boolean).join(', ') });
    },
    artist: async () => {
      const a = await get(`artists/${id}`);
      show({ title: a.name, image: a.thumbnail, detail: a.monthlyListeners ? `${a.monthlyListeners} monthly listeners` : '' });
    },
    room: async () => {
      const room = (await get('rooms?limit=100')).rooms.find((r) => r.id === id);
      if (room) show({ title: room.name, detail: room.description, tags: room.tags, image: room.currentSong?.thumbnail });
    },
    user: async () => {
      const u = await get(`users/${id}`);
      show({ title: u.name, detail: u.bio || (u.username ? `@${u.username}` : ''), image: u.profileUrl, initial: u.name?.[0]?.toUpperCase() });
    },
    playlist: async () => {}, // playlists need a login, so nothing about them is shown here
  };
  if (type === 'artist' || type === 'user') $('cover').classList.add('round');
  load[type]().catch(() => {}); // the buttons work without the details

  // Try the app straight away on Android. If it is not installed the page simply stays.
  if (android) {
    setTimeout(() => { location.href = appLink; }, 400);
  }
})();
