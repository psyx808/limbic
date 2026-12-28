# Markdown

> [!TIP] Same look, no scripting
> Any note that ends in `.md` is drawn like this one. Run `l -e markdown` to see the source.

## 🔠 Headings
### h3 · section
#### h4 · topic
##### h5 · detail
###### h6 · fine print

## 📝 Text
**Bold**, *italic*, `code`, ==highlight==, ~~gone~~, a [link](https://github.com/psyx808/limbic), a [[style showcase]] and a #tag.

> The street finds its own uses for things.
> — William Gibson

## 💻 Commands
Shell blocks become prompts you can copy with `l -y markdown`.

```bash
ssh -L <local_port>:localhost:<remote_port> <user>@<host>
docker run --rm -it -v "$PWD:/work" alpine sh
```

## 🧬 Code
```javascript
const neon = (text) => {
  // paint it violet and green
  return `glow(${text})`;
};
```

## 📊 Tables
| Tool | What for | Stars |
|:-----|:--------:|------:|
| `fzf` | live search | 5 |
| `kitty` | real font sizes and images | 5 |
| `chafa` | images everywhere else | 4 |

## ✅ Lists
- one
  - nested
- two

1. first
2. second

- [x] done
- [ ] to do

## 🛸 Callouts
> [!NOTE]
> The same ones Obsidian uses.

> [!WARNING] With your own title
> Several lines
> are fine too.

> [!DANGER]
> Hot.

## 🌆 Images
![neon_city.png](neon_city.png)

---
