local driverOk, driverResult = pcall(function()
if ComplaintMonitorRuntime == nil or
   ComplaintMonitorRuntime.requestComplaintHistory == nil or
   ComplaintMonitorRuntime.takePendingRecords == nil then
    return 'E:soito_missing'
end

if ComplaintMonitorPolling == nil then
    ComplaintMonitorPolling = {
        candidates = {},
        candidatesByIdentifier = {},
        candidateIndex = 1,
        cooldownTicks = 0,
        captureError = '',
        buildingBaseline = true,
    }
end

local pollingState = ComplaintMonitorPolling
if pollingState.buildingBaseline == nil then pollingState.buildingBaseline = true end

local function sanitizeText(value)
    local text = tostring(value or '')
    return string.gsub(text, '[|\r\n]', ' ')
end

local function formatUserIdentifier(value)
    return ComplaintMonitorRuntime.formatIdentifier(value)
end

local accountReady, accountChanged, previousAccountIdentifier, currentAccountIdentifier = ComplaintMonitorRuntime.refreshAccount()
if not accountReady then return '#|soito|account_pending' end
if pollingState.accountGeneration == nil then
    pollingState.accountGeneration = ComplaintMonitorRuntime.accountGeneration or 0
end
if accountChanged or
   pollingState.accountGeneration ~= (ComplaintMonitorRuntime.accountGeneration or 0) then
    pollingState.candidates = {}
    pollingState.candidatesByIdentifier = {}
    pollingState.candidateIndex = 1
    pollingState.cooldownTicks = 0
    pollingState.captureError = ''
    pollingState.buildingBaseline = true
    pollingState.matchStart = nil
    pollingState.accountGeneration = ComplaintMonitorRuntime.accountGeneration or 0
    return '#|soito|account_changed|old=' .. formatUserIdentifier(accountChanged and previousAccountIdentifier or
                             ComplaintMonitorRuntime.previousAccountIdentifier) ..
        '|new=' .. formatUserIdentifier(currentAccountIdentifier)
end

-- KdaMgr.timeData uses the server's match start timestamp (dump verified).
local matchRead, matchStart = pcall(function()
    local kda = CS.Kyrios.KyriosFramework.KdaMgr
    return kda and kda.timeData and tonumber(kda.timeData.ServerGameStartTime) or 0
end)
if matchRead and matchStart > 0 and pollingState.matchStart ~= matchStart then
    pollingState.matchStart = matchStart
    pollingState.candidates = {}
    pollingState.candidatesByIdentifier = {}
    pollingState.candidateIndex = 1
    pollingState.cooldownTicks = 0
    return '#|soito|match|start=' .. tostring(matchStart)
end

local function captureCandidates()
    local captureSucceeded, captureError = pcall(function()
        local playerCenter = CS.Kyrios.KyriosFramework.playerCenter
        if playerCenter == nil then error('player_center') end
        local allPlayers = playerCenter:GetAllPlayers()
        if allPlayers == nil then error('player_list') end
        for playerIndex = 0, allPlayers.Count - 1 do
            local player = allPlayers[playerIndex]
            if player ~= nil and not player.Computer then
                local userIdentifier = player.PlayerUId
                local worldIdentifier = tonumber(player.LogicWrold) or 0
                if userIdentifier ~= nil and userIdentifier ~= 0 and worldIdentifier > 0 then
                    local identifierKey = formatUserIdentifier(userIdentifier)
                    local baseName = sanitizeText(player.Name)
                    local heroName = ''
                    pcall(function()
                        local linker = player.CaptainLinker and player.CaptainLinker.handle
                        if linker ~= nil then
                            local staticData = linker.TheStaticData
                            if staticData ~= nil and staticData.TheResInfo ~= nil and staticData.TheResInfo.Name ~= nil then
                                heroName = sanitizeText(staticData.TheResInfo.Name)
                            end
                            if heroName == '' and linker.TheActorMeta ~= nil then
                                local cfgId = tonumber(linker.TheActorMeta.ConfigId) or 0
                                if cfgId > 0 then
                                    heroName = sanitizeText(CS.Assets.Scripts.GameSystem.CHeroInfo.GetHeroName(cfgId))
                                end
                            end
                        end
                    end)
                    local displayName = heroName ~= '' and (baseName .. ' (' .. heroName .. ')') or baseName
                    local existing = pollingState.candidatesByIdentifier[identifierKey]
                    if existing == nil then
                        local candidate = {
                            userIdentifier = userIdentifier,
                            worldIdentifier = worldIdentifier,
                            playerName = displayName,
                            hasHeroName = (heroName ~= ''),
                        }
                        pollingState.candidatesByIdentifier[identifierKey] = candidate
                        pollingState.candidates[#pollingState.candidates + 1] = candidate
                    elseif not existing.hasHeroName and heroName ~= '' then
                        existing.playerName = displayName
                        existing.hasHeroName = true
                    end
                end
            end
        end
    end)
    if not captureSucceeded then pollingState.captureError = sanitizeText(captureError) end
end

local function splitRecordFields(recordLine)
    local recordFields = {}
    for fieldValue in string.gmatch(recordLine .. '|', '(.-)|') do
        recordFields[#recordFields + 1] = fieldValue
    end
    return recordFields
end

local function convertRecords(recordText)
    local convertedRecords = {}
    for recordLine in string.gmatch(recordText .. '\n', '(.-)\n') do
        local recordKind = string.sub(recordLine, 1, 1)
        if recordKind == 'R' or recordKind == 'B' then
            local recordFields = splitRecordFields(recordLine)
            local reporterIdentifier = recordFields[2] or '0'
            local reporterCandidate = pollingState.candidatesByIdentifier[reporterIdentifier]
            local reporterName = reporterCandidate and reporterCandidate.playerName or
                                 ('UID ' .. reporterIdentifier)
            local targetIdentifier = recordFields[3] or '0'
            local currentAccountIdentifier = recordFields[4] or '0'
            local gameStartTime = recordFields[5] or '0'
            local rawReasons = recordFields[6] or 'Không rõ'
            local complaintResult = recordFields[9] or 'Unknown'
            local displayReasons = recordFields[14] or ''
            convertedRecords[#convertedRecords + 1] = table.concat({
                recordKind, reporterIdentifier, reporterName, targetIdentifier,
                currentAccountIdentifier, gameStartTime, rawReasons,
                complaintResult, displayReasons
            }, '|')
        end
    end
    if #convertedRecords == 0 then return recordText end
    return table.concat(convertedRecords, '\n')
end

local pendingResponse = ComplaintMonitorRuntime.takePendingRecords()
if pendingResponse ~= nil and
   (string.sub(pendingResponse, 1, 2) == 'R|' or string.sub(pendingResponse, 1, 2) == 'B|') then
    return convertRecords(pendingResponse)
end

captureCandidates()
local baselineComplete = #pollingState.candidates > 0
for _, candidate in ipairs(pollingState.candidates) do
    if not (ComplaintMonitorRuntime.baselineByReporter or {})[formatUserIdentifier(candidate.userIdentifier)] then
        baselineComplete = false
        break
    end
end
if pollingState.buildingBaseline and baselineComplete then
    pollingState.buildingBaseline = false
    return '#|soito|baseline_ready|count=' .. tostring(#pollingState.candidates) ..
        '|sent=' .. tostring(ComplaintMonitorRuntime.sentRequestCount or 0) ..
        '|received=' .. tostring(ComplaintMonitorRuntime.receivedResponseCount or 0)
end
if not baselineComplete then pollingState.buildingBaseline = true end

if #pollingState.candidates == 0 then
    return '#|soito|empty|' .. sanitizeText(pollingState.captureError)
end

if pollingState.cooldownTicks > 0 then
    pollingState.cooldownTicks = pollingState.cooldownTicks - 1
    return '#|soito|cooldown|' .. tostring(#pollingState.candidates)
end

if pollingState.candidateIndex > #pollingState.candidates then
    pollingState.candidateIndex = 1
end
local reporterCandidate = pollingState.candidates[pollingState.candidateIndex]
local requestStatus = ComplaintMonitorRuntime.requestComplaintHistory(
    reporterCandidate.userIdentifier, reporterCandidate.worldIdentifier)
if requestStatus == '1' then
    pollingState.candidateIndex = pollingState.candidateIndex + 1
    if pollingState.candidateIndex > #pollingState.candidates then
        pollingState.candidateIndex = 1
        pollingState.cooldownTicks = 40
    end
end
return '#|soito|q=' .. tostring(requestStatus) ..
    '|uid=' .. formatUserIdentifier(reporterCandidate.userIdentifier) ..
    '|count=' .. tostring(#pollingState.candidates) ..
    '|raw=' .. sanitizeText(pendingResponse)
end)
if driverOk then return driverResult end
return 'E:' .. tostring(driverResult)
