const github = 'https://github.com/yate-ge/Lookama'
const releases = github + '/releases'
const mac = import.meta.env.VITE_MAC_DMG_AVAILABLE === 'true'
  ? releases + '/latest/download/Lookama.dmg'
  : releases

export const links = { github, mac, store: '' }
