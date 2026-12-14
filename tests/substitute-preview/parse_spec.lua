local parse = require("plugins.substitute-preview.parse")

describe("substitute-preview.parse", function()
  describe("arguments", function()
    it("returns the arguments as typed, runs of spaces included", function()
      assert.equal("/a  b/c d/g", parse.arguments("s/a  b/c d/g", { "/a", "b/c", "d/g" }))
    end)

    it("skips a range whose pattern holds the same text", function()
      assert.equal("/x/y", parse.arguments("/x/s/x/y", { "/x/y" }))
    end)

    it("accepts an abbreviated command name with a space before the arguments", function()
      assert.equal("/a/b/", parse.arguments("'<,'>sub /a/b/", { "/a/b/" }))
    end)

    it("accepts a range that ends in a mark", function()
      assert.equal("/x/y/", parse.arguments("'a,'bs/x/y/", { "/x/y/" }))
    end)
  end)

  describe("args", function()
    it("splits the pattern, replacement, and flags at the delimiter", function()
      assert.same({ pattern = "foo", replacement = "bar", flags = "g" }, parse.args("/foo/bar/g"))
    end)

    it("leaves the replacement unset until its delimiter is typed", function()
      assert.same({ pattern = "fo", flags = "" }, parse.args("/fo"))
    end)

    it("reads an empty replacement once its delimiter is typed", function()
      assert.same({ pattern = "foo", replacement = "", flags = "" }, parse.args("/foo/"))
    end)

    it("keeps escaped delimiters in place", function()
      assert.same({ pattern = "a\\#b", replacement = "c\\#d", flags = "" }, parse.args("#a\\#b#c\\#d#"))
    end)

    it("ends the flags at a count, and reads the count", function()
      assert.same({ pattern = "a", replacement = "b", flags = "gi", count = 3 }, parse.args("/a/b/gi 3"))
      assert.same({ pattern = "a", replacement = "b", flags = "", count = 3 }, parse.args("/a/b/ 3"))
      assert.same({ pattern = "a", replacement = "b", flags = "" }, parse.args("/a/b/ 0"))
    end)

    it("keeps a delimiter inside a [] collection in the pattern", function()
      assert.same({ pattern = "[^/]*$", replacement = "", flags = "" }, parse.args("/[^/]*$//"))
      assert.same({ pattern = "[/]", replacement = "-", flags = "" }, parse.args("/[/]/-/"))
      assert.same({ pattern = "[]/]", replacement = "x", flags = "" }, parse.args("/[]/]/x/"))
      assert.same({ pattern = "[[:alpha:]/]", replacement = "x", flags = "" }, parse.args("/[[:alpha:]/]/x/"))
    end)

    it("splits at a delimiter inside \\[ ] under \\V, and inside [ ] after \\v", function()
      assert.same({ pattern = "\\V[", replacement = "]", flags = "" }, parse.args("/\\V[/]/"))
      assert.same({ pattern = "\\V\\[/]", replacement = "x", flags = "" }, parse.args("/\\V\\[/]/x/"))
      assert.same({ pattern = "\\V\\v[/]", replacement = "x", flags = "" }, parse.args("/\\V\\v[/]/x/"))
      assert.same({ pattern = "\\M[/]", replacement = "x", flags = "" }, parse.args("/\\M[/]/x/"))
    end)

    it("closes a \\[ collection at its first ], with no leading ] in its body", function()
      assert.same({ pattern = "\\V\\[]", replacement = "]", flags = "" }, parse.args("/\\V\\[]/]/"))
    end)

    it("takes the rest as the pattern when a collection is never closed", function()
      assert.same({ pattern = "[/Z/", flags = "" }, parse.args("/[/Z/"))
    end)

    it("rejects a letter, a digit, or a space as the delimiter", function()
      assert.is_nil(parse.args("g"))
      assert.is_nil(parse.args("3"))
      assert.is_nil(parse.args(" /a/"))
      assert.is_nil(parse.args(""))
    end)
  end)

  describe("regex", function()
    it("follows 'ignorecase'", function()
      assert.equal("\\cfoo", parse.regex("foo", "", { ignorecase = true, smartcase = false }))
      assert.equal("\\Cfoo", parse.regex("foo", "", { ignorecase = false, smartcase = false }))
    end)

    it("matches case when 'smartcase' sees an uppercase letter", function()
      assert.equal("\\CFoo", parse.regex("Foo", "", { ignorecase = true, smartcase = true }))
    end)

    it("skips escaped letters when looking for uppercase", function()
      assert.equal("\\c\\Sfoo", parse.regex("\\Sfoo", "", { ignorecase = true, smartcase = true }))
    end)

    it("skips \\%X and \\_X atoms when looking for uppercase", function()
      assert.equal("\\c\\%Vfoo", parse.regex("\\%Vfoo", "", { ignorecase = true, smartcase = true }))
      assert.equal("\\c\\_Sfoo", parse.regex("\\_Sfoo", "", { ignorecase = true, smartcase = true }))
    end)

    it("sees non-ASCII uppercase", function()
      assert.equal("\\CÄb", parse.regex("Äb", "", { ignorecase = true, smartcase = true }))
    end)

    it("leaves a typed \\c or \\C in charge", function()
      assert.equal("\\Cfoo", parse.regex("\\Cfoo", "", { ignorecase = true, smartcase = true }))
      assert.equal("a\\cB", parse.regex("a\\cB", "I", { ignorecase = false, smartcase = false }))
    end)

    it("lets the i and I flags override the options", function()
      assert.equal("\\cFoo", parse.regex("Foo", "i", { ignorecase = false, smartcase = false }))
      assert.equal("\\Cfoo", parse.regex("foo", "I", { ignorecase = true, smartcase = false }))
    end)
  end)

  describe("is_global", function()
    it("reads the g flag, inverted by 'gdefault'", function()
      assert.is_true(parse.is_global("g", false))
      assert.is_false(parse.is_global("", false))
      assert.is_false(parse.is_global("g", true))
      assert.is_true(parse.is_global("", true))
    end)
  end)

  describe("replacement", function()
    it("previews the replacement as typed", function()
      assert.equal("x", parse.replacement({ pattern = "a", replacement = "x", flags = "g" }))
    end)

    it("previews only the matches under the n flag, which only counts them", function()
      assert.is_nil(parse.replacement({ pattern = "a", replacement = "x", flags = "n" }))
    end)

    it("previews only the matches for an expression, which it won't run", function()
      assert.is_nil(parse.replacement({ pattern = "a", replacement = "\\=1", flags = "" }))
    end)

    it("previews only the matches for an unescaped ~, the previous replacement", function()
      assert.is_nil(parse.replacement({ pattern = "a", replacement = "~x", flags = "" }))
      assert.is_nil(parse.replacement({ pattern = "a", replacement = "\\\\~", flags = "" }))
      assert.equal("\\~x", parse.replacement({ pattern = "a", replacement = "\\~x", flags = "" }))
    end)
  end)

  describe("unpreviewable", function()
    it("finds a buffer-position atom, whole", function()
      assert.equal("\\%V", parse.unpreviewable("a\\%Vb"))
      assert.equal("\\%23l", parse.unpreviewable("\\%23lfoo"))
      assert.equal("\\%>5c", parse.unpreviewable("x\\%>5c"))
      assert.equal("\\%<'m", parse.unpreviewable("\\%<'mx"))
      assert.equal("\\%'m", parse.unpreviewable("\\%'mx"))
      assert.equal("\\%.l", parse.unpreviewable("\\%.lx"))
      assert.equal("\\%#", parse.unpreviewable("\\%#x"))
      assert.equal("\\%^", parse.unpreviewable("\\%^x"))
    end)

    it("finds a multi-line atom", function()
      assert.equal("\\n", parse.unpreviewable("a\\nb"))
      assert.equal("\\_s", parse.unpreviewable("a\\_s*b"))
    end)

    it("returns nil for a pattern one line can evaluate", function()
      assert.is_nil(parse.unpreviewable("a\\\\nb"))
      assert.is_nil(parse.unpreviewable("\\%[ab]\\%d123"))
    end)
  end)

  describe("changes", function()
    it("changes the first match on a line", function()
      assert.same({ { col = 2, end_col = 6, text = "person" } }, parse.changes("b user user", "user", "person", false))
    end)

    it("changes every match on a line when global", function()
      assert.same({
        { col = 2, end_col = 6, text = "person" },
        { col = 7, end_col = 11, text = "person" },
      }, parse.changes("b user user", "user", "person", true))
    end)

    it("leaves the text unset when previewing matches only", function()
      assert.same({ { col = 2, end_col = 6 } }, parse.changes("a user", "user", nil, false))
    end)

    it("expands & and backreferences in the replacement", function()
      assert.same({ { col = 0, end_col = 2, text = "bab" } }, parse.changes("ab", "\\(a\\)\\(b\\)", "\\2&", false))
    end)

    it("reads an insertion as an empty match", function()
      assert.same({ { col = 0, end_col = 0, text = "# " } }, parse.changes("abc", "^", "# ", false))
    end)

    it("raises on a pattern Vim can't compile", function()
      assert.has_error(function()
        parse.changes("a(", "\\(", "x", false)
      end)
    end)
  end)
end)
