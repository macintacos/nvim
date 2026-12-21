local prompt_images = require("plugins.prompt-images")

local function always(answer)
  return function()
    return answer
  end
end

describe("prompt-images", function()
  describe("_mention", function()
    it("turns an image path into an @ mention", function()
      assert.equal("@/tmp/rex-clipboard-1.png", prompt_images._mention("/tmp/rex-clipboard-1.png", always(true)))
    end)

    it("quotes a path with a space", function()
      assert.equal('@"/a b/shot.png"', prompt_images._mention("/a b/shot.png", always(true)))
    end)

    it("unescapes a backslash-escaped path", function()
      assert.equal('@"/a b/shot.png"', prompt_images._mention([[/a\ b/shot.png]], always(true)))
    end)

    it("unwraps a quoted path", function()
      assert.equal('@"/a b/shot.jpg"', prompt_images._mention("'/a b/shot.jpg'", always(true)))
    end)

    it("keeps the whitespace around the path", function()
      assert.equal(" @/tmp/x.PNG ", prompt_images._mention(" /tmp/x.PNG ", always(true)))
    end)

    it("checks the unescaped path", function()
      local checked
      prompt_images._mention([[/a\ b/shot.png]], function(path)
        checked = path
        return true
      end)
      assert.equal("/a b/shot.png", checked)
    end)

    it("leaves a file that is not an image alone", function()
      assert.is_nil(prompt_images._mention("/tmp/notes.txt", always(true)))
    end)

    it("leaves a relative image path alone", function()
      assert.is_nil(prompt_images._mention("shots/x.png", always(true)))
    end)

    it("leaves an image path that names no file alone", function()
      assert.is_nil(prompt_images._mention("/tmp/gone.png", always(false)))
    end)
  end)

  describe("setup", function()
    local paste, detect

    before_each(function()
      paste, detect = vim.paste, package.loaded["agentcomplete.detect"]
    end)

    after_each(function()
      vim.paste, package.loaded["agentcomplete.detect"] = paste, detect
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

      assert.equal("@" .. image, paste_into_new_buffer(true, image))

      vim.fn.delete(image)
    end)

    it("pastes an image path into any other buffer as it is", function()
      local image = vim.fn.tempname() .. ".png"
      vim.fn.writefile({}, image)

      assert.equal(image, paste_into_new_buffer(false, image))

      vim.fn.delete(image)
    end)
  end)
end)
