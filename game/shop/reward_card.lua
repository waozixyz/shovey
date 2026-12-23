local rewards = require("./rewards")
local theme = require("../ui/shovey_theme")
local text = require("../i18n/locales").text
local card = {}
function card.active(view) return view.page ~= "profile" and view.page ~= "island" and rewards.card(view.rewards) ~= nil end
function card.claim(view)
  local modal = rewards.card(view.rewards)
  if not rewards.claimable or not modal or modal.empty or modal.amount or view.rewards.claiming == modal.reward then return end
  if modal.signin then view:open("profile", "dew")
  else rewards.retry(view.rewards, modal.reward, view.now) end
end
function card.draw(view)
  if not card.active(view) then return end
  local modal = rewards.card(view.rewards)
  if modal.reward == "campaign" and modal.empty and not view.rewards.asked.campaign then rewards.close(view.rewards); return end
  local campaign = modal.reward == "campaign"
  local title = text(campaign and "shovey_campaign_reward" or (modal.empty and "shovey_chest_empty" or "shovey_chest_found"))
  local detail
  if modal.empty then detail = text(campaign and "shovey_reward_claimed" or "shovey_chest_empty_detail")
  elseif not rewards.claimable then detail = ""
  elseif modal.signin then detail = text("shovey_reward_signin")
  elseif modal.amount then detail = "+" .. modal.amount .. " " .. text("shovey_dew")
  elseif modal.failed then detail = text(not modal.ineligible and "shovey_reward_failed" or (campaign and "shovey_reward_campaign_requirements" or "shovey_reward_chest_requirements"))
  else detail = text(view.rewards.claiming == modal.reward and "shovey_reward_pending" or "shovey_reward_unclaimed") end
  view.targets = {}
  theme.box(0, 0, view.width, view.height, 0x14200f, nil, 0, 0.55)
  local width, height = math.min(460, view.width - 32), math.min(detail == "" and 150 or 330, view.height - 32)
  local x, y = (view.width - width) / 2, (view.height - height) / 2
  theme.box(x, y, width, height, theme.base, theme.border, 18)
  theme.text(title, x + 20, y + 16, width - 40, 48, 24, "center", nil, true)
  if detail ~= "" then theme.text(detail, x + 24, y + 70, width - 48, height - 150, 19, "center") end
  local retry = rewards.claimable and not modal.empty and not modal.amount and view.rewards.claiming ~= modal.reward
  local buttonWidth = retry and (width - 60) / 2 or width - 48
  theme.action(view, x + 24, y + height - 65, buttonWidth, 44, text("shovey_shop_back"), function() rewards.close(view.rewards) end)
  if retry then
    theme.action(view, x + width - buttonWidth - 24, y + height - 65, buttonWidth, 44,
      text(modal.signin and "shovey_reward_connect" or "shovey_reward_claim"), function() card.claim(view) end, true)
  end
end
return card
