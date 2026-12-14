local parse = require("plugins.substitute-preview.parse")

describe("substitute-preview.parse", function()
  describe("arguments", function()
    it("returns the arguments as typed, runs of spaces included", function()
      assert.equal("/a  b/c d/g", parse.arguments("s/a  b/c d/g", "/a"))
    end)

    it("skips a range whose pattern holds the same text", function()
      assert.equal("/x/y", parse.arguments("/x/s/x/y", "/x/y"))
    end)

    it("accepts an abbreviated command name with a space before the arguments", function()
      assert.equal("/a/b/", parse.arguments("'<,'>sub /a/b/", "/a/b/"))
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

    it("ends the flags at a count", function()
      assert.same({ pattern = "a", replacement = "b", flags = "gi" }, parse.args("/a/b/gi 3"))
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
