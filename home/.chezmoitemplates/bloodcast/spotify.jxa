ObjC.import('Foundation')
ObjC.import('AppKit')

const bundle = 'com.spotify.client'

function environment(key) {
  return ObjC.unwrap($.NSProcessInfo.processInfo.environment.objectForKey(key))
}

function settings() {
  const files = $.NSFileManager.defaultManager
  const path = environment('HOME') + '/.bloodcast/plugin-data/spotify/settings.json'
  const config = {autoLaunch: true, volumeStep: 10, trackFormat: 'Title and artist'}
  if (!files.fileExistsAtPath(path)) return config
  const text = $.NSString.alloc.initWithDataEncoding(files.contentsAtPath(path), $.NSUTF8StringEncoding)
  const saved = JSON.parse(ObjC.unwrap(text))
  if (!saved || typeof saved !== 'object' || Array.isArray(saved)) throw new Error('Invalid settings')
  for (const key of Object.keys(config)) {
    if (Object.prototype.hasOwnProperty.call(saved, key)) config[key] = saved[key]
  }
  if (typeof config.autoLaunch !== 'boolean' || !Number.isInteger(config.volumeStep) ||
      config.volumeStep < 1 || config.volumeStep > 100 ||
      !['Title and artist', 'Title only'].includes(config.trackFormat)) throw new Error('Invalid settings')
  return config
}

function clean(value) {
  return String(value || '').replace(/[\x00-\x1f\x7f-\x9f\u2028\u2029]/g, ' ').trim()
}

function currentTrack(app, refresh, config) {
  const state = app.playerState()
  const track = state === 'stopped' ? null : app.currentTrack()
  const title = track && clean(track.name())
  if (!title) return refresh ? '' : 'Spotify stopped'
  const artist = config.trackFormat === 'Title only' ? '' : clean(track.artist())
  const name = artist ? title + ' · ' + artist : title
  const badge = state === 'paused' ? 'Paused' : 'Playing'
  return (badge + ' · ' + name).slice(0, 256).replace(/[\uD800-\uDBFF]$/, '')
}

function scriptCommand(entry, mac, application) {
  const refresh = environment('BLOODCAST_REFRESH') === '1'
  if (refresh && entry !== 'now') throw new Error('Only Now Playing can refresh')
  if (!['toggle', 'next', 'previous', 'louder', 'quieter', 'now'].includes(entry)) {
    throw new Error('Unknown Spotify command')
  }
  const running = () => mac.NSRunningApplication.runningApplicationsWithBundleIdentifier(bundle)
  let apps = running()
  const launching = Number(apps.count) === 0
  if (launching && refresh) return ''

  let config
  try { config = settings() } catch (_) { throw new Error('Check Spotify settings.json') }
  if (launching) {
    if (!config.autoLaunch) throw new Error('Spotify is closed')
    const workspace = mac.NSWorkspace.sharedWorkspace
    const url = workspace.URLForApplicationWithBundleIdentifier(bundle)
    if (!url || !workspace.openURL(url)) throw new Error('Cannot open Spotify')
    for (let attempt = 0; attempt < 60; attempt++) {
      delay(0.1)
      apps = running()
      if (Number(apps.count) && apps.firstObject.finishedLaunching) break
    }
    if (!Number(apps.count) || !apps.firstObject.finishedLaunching) throw new Error('Cannot open Spotify')
  }

  try {
    const app = application(apps.firstObject.processIdentifier)
    if (launching) {
      for (let i = 0; i < 15 && app.playerState() === 'stopped'; i++) delay(0.1)
    }
    switch (entry) {
      case 'toggle':
        // Spotify may already have resumed playback while restoring the queue.
        if (launching) app.play()
        else app.playpause()
        break
      case 'next': app.nextTrack(); break
      case 'previous': app.previousTrack(); break
      case 'louder':
      case 'quieter': {
        const delta = entry === 'louder' ? config.volumeStep : -config.volumeStep
        const volume = Math.max(0, Math.min(100, app.soundVolume() + delta))
        app.soundVolume = volume
        return 'Spotify volume: ' + volume + '%'
      }
      case 'now': return currentTrack(app, refresh, config)
    }
    return ''
  } catch (_) {
    throw new Error('Cannot access Spotify. Check Automation permissions.')
  }
}

function run(args) {
  return scriptCommand(args[0], $, Application)
}
