const github = 'https://github.com/yate-ge/Lookama'
const releases = github + '/releases'

export function siteLinks(dmgAvailable: boolean) {
  return {
    github,
    mac: dmgAvailable ? releases + '/latest/download/Lookama.dmg' : releases,
    store: ''
  }
}
