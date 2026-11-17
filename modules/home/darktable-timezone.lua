-- Every import gets its capture zone as a private tag, timezone|±hh:mm, which the
-- export formulas write as Exif OffsetTime*. Untagged shots default to US Eastern,
-- with daylight time read off the shot's own date; retag a roll shot elsewhere.
local dt = require "darktable"

local function sunday(y, m, nth)  -- day of the month of the nth Sunday
  local first = os.date("*t", os.time{year = y, month = m, day = 1, hour = 12}).wday
  return 1 + (8 - first) % 7 + 7 * (nth - 1)
end

local function eastern(stamp)
  local y, mo, d, h = stamp:match("^(%d+):(%d+):(%d+) (%d+)")
  if not y then return end
  y, mo, d, h = tonumber(y), tonumber(mo), tonumber(d), tonumber(h)
  local t = ((mo * 100 + d) * 100) + h
  local on, off = (300 + sunday(y, 3, 2)) * 100 + 2, (1100 + sunday(y, 11, 1)) * 100 + 2
  return (t >= on and t < off) and "-04:00" or "-05:00"
end

dt.register_event("timezone", "post-import-image", function(_, image)
  for _, tag in ipairs(dt.tags.get_tags(image)) do
    if tag.name:find("^timezone|") then return end
  end
  local zone = eastern(image.exif_datetime_taken)
  if zone then dt.tags.attach(dt.tags.create("timezone|" .. zone), image) end
end)
