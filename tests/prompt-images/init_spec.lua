local prompt_images = require("plugins.prompt-images")

local function always(answer)
  return function()
    return answer
  end
end

local function same(path)
  return path
end

describe("prompt-images", function()
  describe("_mention", function()
    it("turns an image path into an @ mention and a space", function()
      assert.equal("@/tmp/rex-clipboard-1.png ", prompt_images._mention("/tmp/rex-clipboard-1.png", same))
    end)

    it("quotes a path with a space", function()
      assert.equal('@"/a b/shot.png" ', prompt_images._mention("/a b/shot.png", same))
    end)

    it("unescapes a backslash-escaped path", function()
      assert.equal('@"/a b/shot.png" ', prompt_images._mention([[/a\ b/shot.png]], same))
    end)

    it("unwraps a quoted path", function()
      assert.equal('@"/a b/shot.jpg" ', prompt_images._mention("'/a b/shot.jpg'", same))
    end)

    it("keeps the whitespace already around the path", function()
      assert.equal(" @/tmp/x.PNG\n", prompt_images._mention(" /tmp/x.PNG\n", same))
    end)

    it("resolves the unescaped path, and mentions what it resolves to", function()
      local resolved
      local mention = prompt_images._mention([[/a\ b/shot.png]], function(path)
        resolved = path
        return "/tmp/copy.png"
      end)
      assert.equal("/a b/shot.png", resolved)
      assert.equal("@/tmp/copy.png ", mention)
    end)

    it("leaves a file that is not an image alone", function()
      assert.is_nil(prompt_images._mention("/tmp/notes.txt", same))
    end)

    it("leaves a relative image path alone", function()
      assert.is_nil(prompt_images._mention("shots/x.png", same))
    end)

    it("leaves an image path that names no file alone", function()
      assert.is_nil(prompt_images._mention("/tmp/gone.png", always(nil)))
    end)
  end)

  describe("setup", function()
    local paste, detect, pane

    before_each(function()
      paste, detect, pane = vim.paste, package.loaded["agentcomplete.detect"], vim.env.REX_BLOCK
    end)

    after_each(function()
      vim.paste, package.loaded["agentcomplete.detect"], vim.env.REX_BLOCK = paste, detect, pane
      vim.cmd("bwipeout!")
    end)

    local function paste_into_new_buffer(is_prompt, text)
      package.loaded["agentcomplete.detect"] = { detect = always(is_prompt and {} or nil) }
      prompt_images.setup()
      vim.cmd("enew")
      vim.paste({ text }, -1)
      return vim.api.nvim_get_current_line()
    end

    it("pastes an image path into an agent prompt as a mention", function()
      local image = vim.fn.tempname() .. ".png"
      vim.fn.writefile({}, image)

      assert.equal("@" .. image .. " ", paste_into_new_buffer(true, image))

      vim.fn.delete(image)
    end)

    it("mentions a copy of an image uploaded to its own pane, which Rex deletes with the pane", function()
      vim.env.REX_BLOCK = "block:01a29a68-eda8"
      local uploads = vim.fn.tempname()
      local image = uploads .. "/01a29a68-eda8/3207d0f6/shot.png"
      vim.fn.mkdir(vim.fs.dirname(image), "p")
      vim.fn.writefile({ "pixels" }, image)

      local copy = assert(paste_into_new_buffer(true, image):match("^@(.*%.png) $"))
      vim.fn.delete(uploads, "rf")

      assert.same({ "pixels" }, vim.fn.readfile(copy))

      vim.fn.delete(copy)
    end)

    it("mentions an image uploaded to another pane where it is", function()
      vim.env.REX_BLOCK = "block:01a29a68-eda8"
      local uploads = vim.fn.tempname()
      local image = uploads .. "/01a291d6-c112/3207d0f6/shot.png"
      vim.fn.mkdir(vim.fs.dirname(image), "p")
      vim.fn.writefile({}, image)

      assert.equal("@" .. image .. " ", paste_into_new_buffer(true, image))

      vim.fn.delete(uploads, "rf")
    end)

    it("pastes an image path into any other buffer as it is", function()
      local image = vim.fn.tempname() .. ".png"
      vim.fn.writefile({}, image)

      assert.equal(image, paste_into_new_buffer(false, image))

      vim.fn.delete(image)
    end)
  end)
end)
