local theme = require("./shovey_theme")
local text = require("../i18n/locales").text
local updates = require("../profile/campaign_updates")
local question = {}

function question.active(view)
  local state = view.campaignUpdates
  return view.page == "play" and not view.mini and state and state.choice ~= "on" and state.choice ~= "off"
end

function question.draw(view)
  view.targets = {}
  local width, height = math.min(view.width - 24, 480), 188
  local x, y = (view.width - width) / 2, (view.height - height) / 2
  theme.box(0, 0, view.width, view.height, 0x110b22, nil, nil, 0.66)
  theme.box(x, y + 5, width, height, 0x180c26, nil, 18)
  theme.box(x, y, width, height, 0x352449, 0xf5bc6a, 18)
  theme.text(text("shovey_updates_question"), x + 20, y + 16, width - 40, 88, 22, "center", 0xffefcc, true)
  local half = (width - 44) / 2
  for index, enabled in ipairs({ false, true }) do
    theme.action(view, x + 16 + (index - 1) * (half + 12), y + 116, half, 52,
      text(enabled and "shovey_updates_yes" or "shovey_updates_no"), function()
        if updates.set(view.campaignUpdates, enabled) then view:invalidateControls() else view.saveFailed = true end
      end, enabled)
  end
end

return question
