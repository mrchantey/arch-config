// The Claude desktop app in Zed's Gruvbox Light Soft by day and Omarchy's Everforest by
// night. The app follows the system's light or dark mode, so with its Appearance on System
// `scripts/theme-toggle.sh` changes it along with the desktop. Terminals draw no look.
//
// `make-colors.js` is a copy of the `plugin-authoring` skill's, never edited: copy it
// again when a Claude update leaves colors behind.
import type { Register, ThemeSetArgs } from 'claude-code'

import { makeColors } from './make-colors.js'

export const { theme, problems } = makeColors({
  label: 'Omarchy',
  // Gruvbox Light Soft as Zed draws it: its panel color behind, its editor color in front.
  light: {
    gray: {
      anchors: {
        'surface-0': '#ecdcb3',
        'surface-1': '#efe1b8',
        'surface-2': '#f2e5bc',
        'surface-3': '#f2e5bc',
        'text-primary': '#282828',
        'text-secondary': '#3c3836',
        'text-muted': '#5f5650',
      },
    },
    roles: {
      accent: '#0b6678',
      danger: '#9d0308',
      success: '#797410',
      warning: '#b57615',
      pro: '#8f3e71',
    },
    git: {
      added: '#5f5b0c',
      removed: '#9d0308',
      modified: '#7d4f0d',
      merged: '#8f3e71',
      closed: '#9d0308',
      conflicting: '#7d4f0d',
      draft: '#5f5650',
    },
  },
  // Everforest, from `/usr/share/omarchy/themes/everforest/colors.toml`.
  dark: {
    gray: {
      anchors: {
        'surface-0': '#21272c',
        'surface-1': '#272e33',
        'surface-2': '#2d353b',
        'surface-3': '#2d353b',
        'text-primary': '#e4dcc8',
        'text-secondary': '#d3c6aa',
        'text-muted': '#a9b3ab',
      },
    },
    roles: {
      accent: '#7fbbb3',
      danger: '#e67e80',
      success: '#a7c080',
      warning: '#dbbc7f',
      pro: '#d699b6',
    },
  },
  codeTheme: { light: 'gruvbox-light-soft', dark: 'everforest-dark' },
})

const LOOK: ThemeSetArgs = { colors: theme }

export const register: Register = on => {
  on('session.start', async ($, ev, next) => {
    await $.theme.set(LOOK)
    return next(ev)
  })
}
