<div align="center">

<img src="assets/banner.svg" alt="limbic: fast, light, good-looking notes for your terminal" width="100%">

<br><br>

![Bash](https://img.shields.io/badge/bash-4.4%2B-4dffa1?style=for-the-badge&labelColor=0d0b16&logo=gnubash&logoColor=4dffa1)
![Plain files](https://img.shields.io/badge/storage-plain_files-4de8ff?style=for-the-badge&labelColor=0d0b16)
![Obsidian](https://img.shields.io/badge/pairs_with-obsidian-b26bff?style=for-the-badge&labelColor=0d0b16&logo=obsidian&logoColor=b26bff)
![Desktop](https://img.shields.io/badge/works_on-X11_%2B_Wayland-4dffa1?style=for-the-badge&labelColor=0d0b16)

### 🧠 Your terminal's memory. Just type `l`.

[📦 Install](#-install) · [🚀 First steps](#-first-steps) · [🌃 Full screen](#-full-screen) · [📔 Journal](#-journal) · [🎨 Pretty notes](#-pretty-notes) · [💚 Your files](#-your-files-are-yours) · [📖 Reference](#-reference)

</div>

<br>

<img src="assets/tui.png" alt="Full-screen mode: folders and tags, the list of notes, and a styled preview with a table and a callout" width="100%">

<br>

> [!NOTE]
> ### 💜 From the author 💚
>
> I have been using this tool since 2022 as a companion to Obsidian. Not to replace it, but as a lightweight way to jot down quick, aesthetic notes. Its low RAM usage has saved me from numerous crashes, especially when working with large amounts of notes. On top of that, I can run it straight from the terminal with one simple command:
>
> ```console
> l <keyword_1> <keyword_2> <etc.>
> ```
>
> I call it with the letter `l`, the first one in *limbic*, because no other tool claims that name, and it is very easy to remember.

<img src="assets/divider.svg" alt="" width="100%">

## ✨ Why limbic

<table>
<tr>
<td width="33%" align="center"><img src="assets/divider.svg" alt="" width="270"><h3>⚡</h3><b>One letter</b><br><br><code>l iptables</code><br>finds it and opens it</td>
<td width="33%" align="center"><img src="assets/divider.svg" alt="" width="270"><h3>📥</h3><b>Catch ideas</b><br><br><code>l + buy milk</code><br>no questions asked</td>
<td width="33%" align="center"><img src="assets/divider.svg" alt="" width="270"><h3>🎨</h3><b>Looks great</b><br><br>Big titles, tables,<br>images and themes</td>
</tr>
<tr>
<td align="center"><h3>📔</h3><b>A journal</b><br><br>Moods, a calendar<br>and your streak 🔥</td>
<td align="center"><h3>🌃</h3><b>Full screen</b><br><br>Panels, mouse<br>and previews</td>
<td align="center"><h3>🪶</h3><b>Just files</b><br><br>Plain text in a folder,<br>yours forever</td>
</tr>
</table>

<img src="assets/divider.svg" alt="" width="100%">

## 📦 Install

```console
git clone https://github.com/psyx808/limbic.git
cd limbic
./install.sh
```

🎉 Open a new terminal and type `l`.

<img src="assets/install.png" alt="The installer: it checks the system, installs the program, sets up the shell and lists the optional extras" width="100%">

<details>
<summary><b>👋 Uninstall</b></summary>

<br>

```console
l --uninstall
```

🧹 The program goes. 💚 **Your notes stay.**

<img src="assets/uninstall.png" alt="The uninstaller: what is removed and what stays" width="100%">

</details>

<details>
<summary><b>🧩 What it needs</b></summary>

<br>

✅ **Required:** Linux (or Windows with WSL), bash 4.4+ and the GNU tools that almost every distribution already has.

🌟 **Optional.** The installer tells you which ones you are missing:

| | Tool | What for |
|:-:|:--|:--|
| 📋 | **xclip** on X11, **wl-clipboard** on Wayland | Copying |
| 🔭 | [fzf](https://github.com/junegunn/fzf) | Live search |
| 🐱 | [kitty](https://sw.kovidgoyal.net/kitty/) 0.40+ | Real font sizes and images |
| 🌆 | [chafa](https://hpjansson.org/chafa/) or ImageMagick | Images in other terminals |
| 💾 | git | History and sync |
| 📄 | poppler-utils | Preview of PDF files |
| 😀 | An emoji font, like Noto Color Emoji | Icons in color |
| 🤓 | A [Nerd Font](https://www.nerdfonts.com/) | A few extra icons |

**Debian, Ubuntu**

```console
sudo apt install fzf git wl-clipboard xclip chafa poppler-utils fonts-noto-color-emoji
```

**Arch**

```console
sudo pacman -S fzf git kitty wl-clipboard xclip chafa poppler noto-fonts-emoji
```

**Fedora**

```console
sudo dnf install fzf git kitty wl-clipboard xclip chafa poppler-utils google-noto-color-emoji-fonts
```

</details>

<details>
<summary><b>🖥 Desktops and terminals</b></summary>

<br>

limbic lives in the terminal, so your desktop does not matter. Opening and copying notes has been tested with the window managers and terminals of these:

| | Desktop | Terminal |
|:-:|:--|:--|
| 🪟 **X11** | GNOME, KDE Plasma, Xfce, MATE, Cinnamon, LXQt, LXDE, i3, bspwm | GNOME Terminal, Konsole, Xfce Terminal, MATE Terminal, xterm, QTerminal, LXTerminal, Alacritty, kitty |
| 🌊 **Wayland** | GNOME, KDE Plasma, sway | Clipboard only |

Hyprland copies with the same tool as sway, `wl-clipboard`.

🐱 **kitty is the recommended terminal**: titles get real font sizes. Everywhere else they are drawn with block letters.

☀️ On a light terminal, limbic picks its light theme the first time.

</details>

<img src="assets/divider.svg" alt="" width="100%">

## 🚀 First steps

| | Type this | And this happens |
|:-:|:--|:--|
| 📥 | `l + buy a new ssd` | Saved to your inbox |
| 🌱 | `l -c` | A new note |
| ⚡ | `l iptables` | Finds it by name |
| 🔬 | `l -g "port 22"` | Finds it by what is inside |
| 📋 | `l -y ssh` | Copies a command and asks for its `<blanks>` |
| 📝 | `l -e ssh` | Edits it |
| 🎬 | `l --demo` | Shows everything a note can do |

### 🔮 Your categories, not mine

The first time, limbic asks **where** to keep your notes and **what** they are about. Pick some, write your own, or skip it all.

<img src="assets/setup.png" alt="First run: choosing the notes folder, the interests, and writing your own categories" width="100%">

| | Later on | |
|:-:|:--|:--|
| ➕ | `l -n music/piano 🎹` | New category |
| 👾 | `l -i science/chemistry 🧪 ⚗️` | Change its icon, with one emoji or several |
| 🌳 | `l -l` | See them all |
| 🔮 | `l --setup` | Back to the list of interests |

<details>
<summary><b>😀 The emoji picker</b></summary>

<br>

It opens when you do not give an icon. More than 1,600 emojis.

<img src="assets/emoji.png" alt="Emoji picker with tabs for smileys, people, animals, food, travel, activities, objects, symbols and flags" width="100%">

⌨️ Type to search · <kbd>Tab</kbd> next category · <kbd>+</kbd> add one more · <kbd>Enter</kbd> done

`l --emoji` copies one to use it anywhere.

</details>

<details>
<summary><b>📸 See a category tree and a search</b></summary>

<br>

<table>
<tr>
<td width="50%"><img src="assets/categories.png" alt="Category tree with an icon and a note count for each folder"></td>
<td width="50%"><img src="assets/search.png" alt="Searching for iptables, then opening one of the results"></td>
</tr>
</table>

</details>

<img src="assets/divider.svg" alt="" width="100%">

## 🌃 Full screen

```console
l --tui
```

<img src="assets/tui-reader.png" alt="Reading a note in full screen, with meters and a full-color image" width="100%">

| | Move | | Write | | Organize |
|:-:|:--|:-:|:--|:-:|:--|
| 🧭 | <kbd>↑</kbd> <kbd>↓</kbd> <kbd>←</kbd> <kbd>→</kbd> | 📥 | <kbd>+</kbd> capture | 🚚 | <kbd>m</kbd> move |
| 📖 | <kbd>Enter</kbd> read | 🌱 | <kbd>n</kbd> new note | 🏷 | <kbd>R</kbd> rename |
| 🔍 | <kbd>/</kbd> find | 📝 | <kbd>e</kbd> edit | 👾 | <kbd>i</kbd> emoji |
| 🔬 | <kbd>f</kbd> look inside | 📔 | <kbd>J</kbd> journal | 💣 | <kbd>d</kbd> trash |

❓ <kbd>?</kbd> shows every key. 💡 Want it every time? `l --set tui on`

### 📋 Copying

| Where | Select | Copy |
|:--|:--|:--|
| 👀 **Preview** | Drag, or double click | <kbd>y</kbd> or <kbd>Ctrl</kbd> <kbd>C</kbd> |
| 📖 **Reader** | As always in your terminal | Your own shortcut, like <kbd>Ctrl</kbd> <kbd>Shift</kbd> <kbd>C</kbd> |
| ⌨️ **No mouse** | <kbd>v</kbd> and the arrows | <kbd>y</kbd>, or <kbd>Y</kbd> for the whole note |

<img src="assets/divider.svg" alt="" width="100%">

## 📔 Journal

<img src="assets/journal.png" alt="Journal: a calendar colored by mood, the current streak, what you wrote on this day in past years, and today's page" width="100%">

| | Type this | And this happens |
|:-:|:--|:--|
| 📔 | `l -j` | Opens today, with the cursor on the last line |
| ✍️ | `l -j what a day 🎉` | Adds a line, with the time |
| 📖 | `l -p` | Prints today. `l -p yesterday` works too |
| 🔎 | `l -a` | Every page: pick one to read or edit |
| 📅 | `l -J` | Calendar, moods 😄 and streak 🔥 |

🔒 **Private by default.** Only your user can read it, and it stays out of git until you say so. It is not encrypted.

<details>
<summary><b>📚 Already keep a diary? Do not change a thing</b></summary>

<br>

limbic finds a folder named `journal`, `diary` or `diario`, reads it as it is, and new pages follow the layout you already use:

| Layout | Example |
|:--|:--|
| 📄 One file per day | `journal/2026-12-28.md` (default, same as Obsidian) |
| 🗂 Year, month, day | `diary/2026/12/28` |
| 🔀 Both | `journal/2026/12/2026-12-28.md` |

📁 Another folder: `l --set journal <folder>`<br>
🧩 Another layout: `l --set journal_format %Y/%m/%d.md`<br>
📝 Your own template: `~/.local/share/limbic/journal.md`, with `{{date}}` and `{{title}}`

</details>

<details>
<summary><b>🔎 See the list of pages</b></summary>

<br>

<img src="assets/pages.png" alt="Every journal page in a list, with its date, mood and first line, and a filter on top" width="100%">

</details>

<img src="assets/divider.svg" alt="" width="100%">

## 🎨 Pretty notes

<table>
<tr>
<td width="50%"><img src="assets/showcase-1.png" alt="Example note: six heading sizes, colors, text styles, commands and highlighted code"></td>
<td width="50%"><img src="assets/showcase-2.png" alt="Example note: tables, boxes, callouts, lists, meters and an image"></td>
</tr>
</table>

📝 **Write Markdown.** Name it `something.md` and limbic draws it. Tables, callouts, code, images, tasks, `#tags` and `[[links]]` all work.

✨ **Want more?** `l -s` creates a styled note, with colors, boxes and meters.

<details>
<summary><b>✨ Everything a styled note can use</b></summary>

<br>

A styled note is a small bash script with these blocks:

| | Block | Result |
|:-:|:--|:--|
| 🔠 | `h1` … `h6` | Titles, from largest to smallest |
| ⌨️ | `p 'command'` | A prompt with the command in color |
| 💻 | `code python <<'END'` | Highlighted code |
| 📊 | `table "A \| B" "1 \| 2"` | A table. `-a lcr` aligns the columns |
| 📦 | `box -c green -t "Title" "…"` | A box |
| 💬 | `note` `tip` `warning` `danger` | Callouts |
| 🗣 | `quote "text" "author"` | A quote |
| ✅ | `li` `task` `task -x` | Item, pending task, finished task |
| 🏷 | `badge one two three` | Labels |
| 🔋 | `bar 70 "label"` | A meter |
| 🌆 | `show -w 60 -t "caption" image.png` | An image |
| ✍️ | `text "…"` | **Bold**, *italic*, `code`, ==highlight== and links |
| 📐 | `h` `left` `center` `right` | An aligned line |
| 🌈 | `grad` `hr` | Gradient text, separator |

🎨 Colors: `-c violet` or `-c "#ff9e5c"`. 📐 Alignment: `-l`, `-m` or `-r`.

> [!WARNING]
> Styled notes are scripts: opening one with `l` **runs it**. Only open the ones you trust. Markdown and plain notes are never executed, and neither the previews nor the full-screen mode run anything without asking.

</details>

### 🌈 Themes

<img src="assets/themes.svg" alt="The built-in themes: neon, synthwave, matrix, midnight, catppuccin, gruvbox, nord and light" width="100%">

```console
l --theme
```

🖌 To make your own, copy one from `lib/themes` into `~/.local/share/limbic/themes`.

<img src="assets/divider.svg" alt="" width="100%">

## 💚 Your files are yours

| | |
|:-:|:--|
| 📁 | **You choose where they live.** The default is `~/note` |
| 🛡 | **Nothing is overwritten.** If a name is taken, limbic stops and tells you |
| 💾 | **A full disk does not ruin them.** When limbic changes a file, it finishes the new version before replacing the old one |
| 🗑 | **Deleted notes go to a trash.** `l -u` brings them back |
| 🤝 | **It gets along with Obsidian.** Share the same folder: its trash and its settings are left alone |
| 👋 | **Uninstalling keeps your notes** |

<img src="assets/divider.svg" alt="" width="100%">

## 📖 Reference

<details open>
<summary><b>⚡ Every option</b></summary>

<br>

<img src="assets/help.png" alt="The help screen, with every option" width="100%">

🧪 Filters combine: `l -d linux -g iptables` · `l -T pdf invoice`

</details>

<details>
<summary><b>🔭 Live search with fzf</b></summary>

<br>

<img src="assets/live.png" alt="Live search: matching notes next to a styled preview" width="100%">

`l -F` opens it. `l --set live on` uses it for every search.

<kbd>Enter</kbd> open · <kbd>Ctrl</kbd> <kbd>E</kbd> edit · <kbd>Ctrl</kbd> <kbd>Y</kbd> copy a command · <kbd>Esc</kbd> leave

</details>

<details>
<summary><b>🔗 Tags and links</b></summary>

<br>

| | |
|:--|:--|
| `l -t` | 🏷 Every tag |
| `l -t network vpn` | 🔎 Notes that have both |
| `l -o ssh` | 🔗 Follows a `[[link]]` inside a note |

</details>

<details>
<summary><b>⏳ History and sync</b></summary>

<br>

| | |
|:--|:--|
| `l --set git on` | 💾 Saves every change to git |
| `l -H iptables` | ⏳ How a note evolved |
| `l -S` | ☁️ Pulls and pushes to your remote |

🔒 Use a private repository: notes are uploaded as they are.

</details>

<details>
<summary><b>🔧 Settings</b></summary>

<br>

Change them with `l --set <key> <value>`. They are saved in `~/.local/share/limbic/config`.

| | Key | Default | |
|:-:|:--|:--|:--|
| 📁 | `notes_dir` | `~/note` | Your notes |
| 🎨 | `theme` | `neon` | Colors |
| 🌃 | `tui` | `off` | Full screen with plain `l` |
| 🔭 | `live` | `off` | Live search everywhere |
| 📝 | `editor` | `$EDITOR`, or nvim | Your editor |
| 💾 | `git` | `off` | Save every change |
| 📔 | `journal` | `journal`, `diary` or `diario` | Folder of the journal |
| 🗂 | `journal_format` | the one you already use | Layout of new pages |
| 🔒 | `journal_sync` | `off` | Include the journal in git |
| 📥 | `inbox` | `inbox.md` | Quick captures |
| 🤓 | `nerd` | `auto` | Nerd Font icons |
| 🎞 | `motion` | `on` | Animations |
| 🌆 | `images` | `img`, in your pictures | Where `show` looks |
| 📄 | `pdf_viewer` | your default one | PDF viewer |

</details>

<details>
<summary><b>👾 Icons and your own packs</b></summary>

<br>

Icons live in `.categories.conf`, inside your notes:

```text
linux|🐧
chemistry|🧪 ⚗️
linux/tasks|+🔧
*/tasks|🔧
```

- `+🔧` is added next to the icon of the parent: 🐧 🔧
- `*/tasks` applies to every folder with that name

📦 To share a set of categories, copy a file from `lib/packs` into `~/.local/share/limbic/packs`. It shows up in `l --setup`.

</details>

<details>
<summary><b>🗺 Project layout</b></summary>

<br>

```text
l                 ⚡ the command
lib/style.sh      🎨 titles, tables, images and Markdown
lib/tui.sh        🌃 full-screen mode
lib/ui.sh         📦 look of the installer
lib/themes/       🌈 color themes
lib/packs/        🔮 category sets
lib/emoji.txt     😀 emojis
examples/         🎬 the two example notes
shell/            🐚 completion for bash, zsh and fish
```

</details>

<br>

<div align="center">

<img src="assets/divider.svg" alt="" width="60%">

💜 **Made for people who live in the terminal** 💚

<sub>Emoji names from <a href="https://github.com/milesj/emojibase">emojibase</a> (MIT)</sub>

</div>
