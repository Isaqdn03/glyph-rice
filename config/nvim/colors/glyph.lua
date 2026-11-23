-- Glyph: the shell's palette, read from ~/.config/demonshot/nvim.json (Theme.nvim() writes it on every colour change
-- and sends SIGUSR1; the Signal autocmd below reloads). No bg, so glass mode shows through; red only for errors.
-- Mono (Glyph's own greys) tells syntax apart by weight and grey level; a palette colours it from its ansi.
-- Link: ~/.config/nvim/colors/glyph.lua -> this file.

local glyph = {
  mono = true, light = false, bg = '#000000', s1 = '#0E0E0E', s2 = '#1A1A1A', s3 = '#2A2A2A',
  mute = '#4A4A4A', grey = '#8C8C8C', fg = '#F2F2F2', ink = '#000000', accent = '#F2F2F2', red = '#D71921',
}

local function load()
  local ok, p = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(vim.fn.expand('~/.config/demonshot/nvim.json')), '\n'))
  end)
  if ok and type(p) == 'table' and p.fg and p.bg then
    vim.g.glyph_palette = p -- last good one: a half-written file keeps it
    return p
  end
  return vim.g.glyph_palette or glyph
end

local function rgb(h) return tonumber(h:sub(2, 3), 16), tonumber(h:sub(4, 5), 16), tonumber(h:sub(6, 7), 16) end
local function mix(a, b, t) -- a toward b by t
  local r1, g1, b1 = rgb(a)
  local r2, g2, b2 = rgb(b)
  local f = function(x, y) return math.floor(x + (y - x) * t + 0.5) end
  return string.format('#%02X%02X%02X', f(r1, r2), f(g1, g2), f(b1, b2))
end

local p = load()
local light = p.light == true
local mono = p.mono ~= false or type(p.ansi) ~= 'table' or #p.ansi < 16
local c = {
  bg = p.bg, s1 = p.s1, s2 = p.s2, s3 = p.s3, mute = p.mute, grey = p.grey, fg = p.fg, ink = p.ink, accent = p.accent, red = p.red,
  dim = mix(p.grey, p.fg, 0.6),
  hi = mix(p.fg, light and '#000000' or '#FFFFFF', 0.5),
}

if vim.o.background ~= (light and 'light' or 'dark') then vim.o.background = light and 'light' or 'dark' end
vim.cmd('highlight clear')
vim.g.colors_name = 'glyph'
vim.o.termguicolors = true

-- syntax roles: greys in mono, the palette's ansi otherwise (its red stays the error's)
local s
if mono then
  s = { str = c.dim, const = c.hi, fn = c.hi, kw = c.grey, type = c.dim, special = c.dim, dir = c.fg,
        warn = c.dim, info = c.grey, hint = c.grey, ok = c.fg, add = c.fg, change = c.dim, del = c.mute, here = c.fg }
else
  local a = p.ansi
  s = { str = a[3], const = a[4], fn = a[5], kw = (a[6]:upper() ~= c.red:upper()) and a[6] or c.accent, type = a[7],
        special = a[7], dir = a[5], warn = a[4], info = a[5], hint = a[7], ok = a[3],
        add = a[3], change = a[5], del = a[2], here = c.accent }
end

local hl = function(group, spec) vim.api.nvim_set_hl(0, group, spec) end

-- editor
hl('Normal', { fg = c.fg })  -- no bg: inherits kitty, works with glass mode
hl('NormalNC', { link = 'Normal' })
hl('NormalFloat', { fg = c.fg, bg = c.s1 })
hl('FloatBorder', { fg = c.s3, bg = c.s1 })
hl('FloatTitle', { fg = c.grey, bg = c.s1, bold = true })
hl('Cursor', { fg = c.bg, bg = c.fg })
hl('CursorLine', { bg = c.s2 })
hl('CursorColumn', { bg = c.s2 })
hl('ColorColumn', { bg = c.s2 })
hl('LineNr', { fg = c.mute })
hl('CursorLineNr', { fg = s.here, bold = true })
hl('SignColumn', {})
hl('FoldColumn', { fg = c.mute })
hl('Folded', { fg = c.grey, bg = c.s2 })
hl('WinSeparator', { fg = c.s3 })
hl('VertSplit', { link = 'WinSeparator' })
hl('EndOfBuffer', { fg = c.s3 })
hl('NonText', { fg = c.s3 })
hl('Whitespace', { fg = c.s3 })
hl('SpecialKey', { fg = c.mute })
hl('Visual', { bg = mono and c.s3 or mix(c.bg, c.accent, 0.25) })
hl('Search', mono and { fg = c.bg, bg = c.dim } or { fg = c.ink, bg = mix(c.bg, c.accent, 0.6) })
hl('IncSearch', mono and { fg = c.bg, bg = c.hi, bold = true } or { fg = c.ink, bg = c.accent, bold = true })
hl('CurSearch', { link = 'IncSearch' })
hl('Substitute', { link = 'IncSearch' })
hl('MatchParen', { fg = mono and c.hi or c.accent, bold = true, underline = true })
hl('StatusLine', { fg = c.fg, bg = c.s2 })
hl('StatusLineNC', { fg = c.grey, bg = c.s1 })
hl('TabLine', { fg = c.grey, bg = c.s1 })
hl('TabLineSel', { fg = c.fg, bg = c.s2, bold = true })
hl('TabLineFill', { bg = c.s1 })
hl('WinBar', { fg = c.grey })
hl('WinBarNC', { fg = c.mute })
hl('Pmenu', { fg = c.fg, bg = c.s2 })
hl('PmenuSel', { fg = c.hi, bg = c.s3, bold = true })
hl('PmenuSbar', { bg = c.s2 })
hl('PmenuThumb', { bg = c.mute })
hl('Title', { fg = c.hi, bold = true })
hl('Directory', { fg = s.dir, bold = true })
hl('ModeMsg', { fg = c.grey })
hl('MoreMsg', { fg = c.grey })
hl('Question', { fg = c.fg })
hl('WarningMsg', { fg = s.warn, bold = true })
hl('ErrorMsg', { fg = c.red, bold = true })
hl('QuickFixLine', { bg = c.s2, bold = true })
hl('SpellBad', { undercurl = true, sp = c.red })
hl('SpellCap', { undercurl = true, sp = c.grey })
hl('SpellRare', { undercurl = true, sp = c.grey })
hl('SpellLocal', { undercurl = true, sp = c.grey })

-- syntax
hl('Comment', { fg = c.grey, italic = true })
hl('Constant', { fg = s.const, bold = mono })
hl('String', { fg = s.str })
hl('Character', { link = 'String' })
hl('Number', { link = 'Constant' })
hl('Boolean', { link = 'Constant' })
hl('Float', { link = 'Constant' })
hl('Identifier', { fg = c.fg })
hl('Function', { fg = s.fn, bold = true })
hl('Statement', { fg = s.kw, bold = true })
hl('Keyword', { link = 'Statement' })
hl('Conditional', { link = 'Statement' })
hl('Repeat', { link = 'Statement' })
hl('Label', { link = 'Statement' })
hl('Exception', { link = 'Statement' })
hl('Operator', { fg = c.grey })
hl('PreProc', { fg = mono and c.grey or s.kw })
hl('Include', { link = 'Statement' })
hl('Type', { fg = s.type, italic = true })
hl('StorageClass', { link = 'Statement' })
hl('Special', { fg = s.special })
hl('Delimiter', { fg = c.grey })
hl('Underlined', { underline = true })
hl('Todo', { fg = c.bg, bg = mono and c.dim or s.warn, bold = true })
hl('Error', { fg = c.red })

-- treesitter / lsp
hl('@variable', { fg = c.fg })
hl('@variable.builtin', { fg = s.special, italic = true })
hl('@variable.member', { fg = c.fg })
hl('@property', { fg = c.fg })
hl('@punctuation', { link = 'Delimiter' })
hl('@constructor', { link = 'Function' })
hl('@tag', { link = 'Statement' })
hl('@tag.attribute', { fg = s.type, italic = true })
hl('@tag.delimiter', { link = 'Delimiter' })
hl('@markup.heading', { link = 'Title' })
hl('@markup.strong', { bold = true })
hl('@markup.italic', { italic = true })
hl('@markup.link.url', { fg = mono and c.grey or s.fn, underline = true })
hl('@markup.raw', { fg = s.str })
hl('@lsp.type.comment', {})

-- diagnostics: only errors get the red
hl('DiagnosticError', { fg = c.red })
hl('DiagnosticWarn', { fg = s.warn })
hl('DiagnosticInfo', { fg = s.info })
hl('DiagnosticHint', { fg = s.hint })
hl('DiagnosticOk', { fg = s.ok })
hl('DiagnosticUnderlineError', { undercurl = true, sp = c.red })
hl('DiagnosticUnderlineWarn', { undercurl = true, sp = s.warn })
hl('DiagnosticUnderlineInfo', { undercurl = true, sp = s.info })
hl('DiagnosticUnderlineHint', { undercurl = true, sp = s.hint })
hl('DiagnosticUnnecessary', { fg = c.mute })

-- diff: shades in mono, tints of the palette otherwise
if mono then
  hl('DiffAdd', { bg = c.s2 })
  hl('DiffChange', { bg = c.s1 })
  hl('DiffText', { bg = c.s3, bold = true })
  hl('DiffDelete', { fg = c.mute, bg = c.s1 })
else
  hl('DiffAdd', { bg = mix(c.bg, s.add, 0.18) })
  hl('DiffChange', { bg = mix(c.bg, s.change, 0.12) })
  hl('DiffText', { bg = mix(c.bg, s.change, 0.3), bold = true })
  hl('DiffDelete', { fg = c.mute, bg = mix(c.bg, s.del, 0.15) })
end
hl('Added', { fg = s.add })
hl('Changed', { fg = s.change })
hl('Removed', { fg = s.del })

-- :terminal matches kitty
if type(p.ansi) == 'table' and #p.ansi >= 16 then
  for i = 0, 15 do vim.g['terminal_color_' .. i] = p.ansi[i + 1] end
else
  vim.g.terminal_color_0 = c.s1
  vim.g.terminal_color_8 = c.mute
  vim.g.terminal_color_1 = c.red
  vim.g.terminal_color_7 = c.dim
  vim.g.terminal_color_15 = c.fg
end

-- the shell changed colour: reload, if glyph is still the scheme
vim.api.nvim_create_autocmd('Signal', {
  group = vim.api.nvim_create_augroup('glyph_palette', { clear = true }),
  pattern = 'SIGUSR1',
  callback = function()
    if vim.g.colors_name == 'glyph' then vim.schedule(function() vim.cmd.colorscheme('glyph') end) end
  end,
})
