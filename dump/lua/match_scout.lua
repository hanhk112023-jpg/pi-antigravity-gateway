
local ok, err = pcall(function()
  local GS = CS.Assets.Scripts.GameSystem
  local UI = CS.Assets.Scripts.UI
  local CSID = M or CS.CSProtocol.CSCMD_ID_DEF

  local function getInst(cls)
    if cls == nil then return nil end
    local ok1, r1 = pcall(function() return cls.instance end)
    if ok1 and r1 ~= nil then return r1 end
    local ok2, r2 = pcall(function() return cls.Instance end)
    if ok2 and r2 ~= nil then return r2 end
    local ok3, r3 = pcall(function() return cls.GetInstance() end)
    if ok3 and r3 ~= nil then return r3 end
    local ok4, r4 = pcall(function() return cls:GetInstance() end)
    if ok4 and r4 ~= nil then return r4 end
    return nil
  end

  if MatchScoutRuntime == nil then
    MatchScoutRuntime = {
      players = {},
      cache = {},
      activeDetailKey = nil,
      activeDetailTime = 0,
      activeHistoryKey = nil,
      activeHistoryTime = 0,
      handlersInstalled = false,
      orig2607 = nil,
      orig1442 = nil,
      matchKey = '',
      sentCount = 0,
      recvCount = 0,
      lastErr = '',
    }
  end

  local function safeStr(v)
    if v == nil then return '' end
    local s = tostring(v)
    s = s:gsub('[|\n\r]', ' ')
    return s
  end

  local function pick(tbl, k1, k2, k3)
    if tbl == nil then return nil end
    if k1 ~= nil and tbl[k1] ~= nil then return tbl[k1] end
    if k2 ~= nil and tbl[k2] ~= nil then return tbl[k2] end
    if k3 ~= nil and tbl[k3] ~= nil then return tbl[k3] end
    return nil
  end

  local function readBytesToString(b)
    if b == nil then return '' end
    if type(b) == 'string' then
      local s = b:match('^[^%z]*') or b
      return safeStr(s)
    end
    local okS1, res1 = pcall(function()
      return CS.StringHelper.UTF8BytesToString(b)
    end)
    if okS1 and res1 ~= nil and res1 ~= '' then
      return safeStr(res1)
    end
    local okS2, res2 = pcall(function()
      return CS.Utility.UTF8Convert(b)
    end)
    if okS2 and res2 ~= nil and res2 ~= '' then
      return safeStr(res2)
    end
    local okS3, res3 = pcall(function()
      local raw = CS.System.Text.Encoding.UTF8:GetString(b)
      if raw ~= nil then return raw:match('^[^%z]*') or raw end
      return ''
    end)
    if okS3 and res3 ~= nil and res3 ~= '' then
      return safeStr(res3)
    end
    local okB, sB = pcall(function()
      local t = {}
      if type(b) == 'table' then
        for i = 1, #b do
          local v = tonumber(b[i])
          if not v or v == 0 then break end
          t[#t + 1] = string.char(v)
        end
      else
        local len = tonumber(b.Length or b.Count or 0) or 0
        for i = 0, len - 1 do
          local v = tonumber(b[i])
          if not v or v == 0 then break end
          t[#t + 1] = string.char(v)
        end
      end
      return table.concat(t)
    end)
    if okB and sB ~= nil and sB ~= '' then
      return safeStr(sB)
    end
    return ''
  end

  local function harvestFromProfile(prof, forcedKey)
    if prof == nil then return false end
    local okP, applied = pcall(function()
      local uKey = forcedKey
      if uKey == nil or uKey == '' or uKey == '0' then
        if prof.m_uuid ~= nil and tostring(prof.m_uuid) ~= '0' then
          uKey = tostring(prof.m_uuid)
        elseif prof.m_uuidStr ~= nil and prof.m_uuidStr ~= '' and prof.m_uuidStr ~= '0' then
          uKey = tostring(prof.m_uuidStr)
        end
      end
      if uKey == nil or uKey == '' or uKey == '0' then return false end
      local entry = MatchScoutRuntime.cache[uKey] or {}
      local wasNew = not entry.detailDone
      MatchScoutRuntime.cache[uKey] = entry
      local nm = safeStr(prof:Name())
      if nm ~= '' then entry.name = nm end
      local gr = tonumber(prof:GetRankGrade() or 0) or 0
      if gr == 0 and prof.GetHistoryHighestRankGrade ~= nil then
        gr = tonumber(prof:GetHistoryHighestRankGrade() or 0) or 0
      end
      local sc = tonumber((prof.GetRankScore and prof:GetRankScore()) or 0) or 0
      local rc = tonumber((prof.GetRankClass and prof:GetRankClass()) or 0) or 0
      if gr > 0 then
        entry.grade = gr
        entry.rankClass = (sc > 0) and sc or rc
      end
      -- Đọc tỷ lệ thắng MÙA HIỆN TẠI từ mFightStatData.stCurSeasonFightStatData
      pcall(function()
        local fsd = prof.mFightStatData and prof.mFightStatData.stCurSeasonFightStatData
        if fsd ~= nil and fsd.astModeFightRecordList ~= nil then
          local mCnt = tonumber(fsd.iModeCnt or 0) or 0
          local sWins = 0
          local sLoses = 0
          for mi = 0, mCnt - 1 do
            local mRec = fsd.astModeFightRecordList[mi]
            local cmd = mRec and mRec.stFightStatData and mRec.stFightStatData.stClassicModeData
            if cmd ~= nil then
              local w = tonumber(cmd.iWinNum or 0) or 0
              local l = tonumber(cmd.iLoseNum or 0) or 0
              local mType = tonumber(mRec.iModeType or -1) or -1
              -- Ưu tiên chế độ Đấu Hạng (iModeType == 1 hoặc 4)
              if mType == 1 or mType == 4 then
                if w + l > 0 then
                  sWins = w
                  sLoses = l
                  break
                end
              elseif sWins + sLoses == 0 and w + l > 0 then
                sWins = w
                sLoses = l
              end
            end
          end
          if sWins + sLoses > 0 then
            entry.seasonWinRate = math.floor((sWins * 100 / (sWins + sLoses)) + 0.5)
          end
        end
      end)
      local tf = tonumber((prof.RankTotalGameCnt and prof:RankTotalGameCnt()) or 0) or 0
      local tw = tonumber((prof.RankWinGameCnt and prof:RankWinGameCnt()) or 0) or 0
      if tf <= 0 and prof.Pvp5V5TotalGameCnt ~= nil then
        tf = tonumber(prof:Pvp5V5TotalGameCnt() or 0) or 0
        tw = tonumber((prof.Pvp5V5WinGameCnt and prof:Pvp5V5WinGameCnt()) or 0) or 0
      end
      if tf > 0 then
        entry.careerWinRate = math.floor((tw * 100 / tf) + 0.5)
      end
      if gr > 0 or nm ~= '' then
        entry.detailDone = true
        if MatchScoutRuntime.activeDetailKey == uKey then
          MatchScoutRuntime.activeDetailKey = nil
        end
        return wasNew
      end
      return false
    end)
    return okP and applied
  end

  local function harvestSystemProfiles(selfKey)
    pcall(function()
      local rm = (N and N.CRoleInfoManager and N.CRoleInfoManager.instance)
                 or (GS.CRoleInfoManager and GS.CRoleInfoManager.instance)
      local master = rm and rm:GetMasterRoleInfo()
      if master ~= nil and selfKey ~= nil and selfKey ~= '0' then
        if MatchScoutRuntime.selfProf == nil then
          MatchScoutRuntime.selfProf = GS.CPlayerProfile()
        end
        MatchScoutRuntime.selfProf:ConvertRoleInfoData(master)
        harvestFromProfile(MatchScoutRuntime.selfProf, selfKey)
      end
    end)
    pcall(function()
      local pis = GS.CPlayerInfoSystems and GS.CPlayerInfoSystems.instance
      if pis ~= nil then
        local gotMain = false
        if pis.GetProfile ~= nil then
          gotMain = harvestFromProfile(pis:GetProfile(), nil)
        end
        if pis.GetReturnPlayerProfile ~= nil then
          harvestFromProfile(pis:GetReturnPlayerProfile(), nil)
        end
        local lst = pis.m_lastShowPlayerInfoProfile
        if lst ~= nil then
          local cnt = tonumber(lst.Count or 0) or 0
          for i = 0, cnt - 1 do
            harvestFromProfile(lst[i], nil)
          end
        end
        if MatchScoutRuntime.autoCloseForm and gotMain and pis.CloseForm ~= nil then
          pcall(function() pis:CloseForm() end)
        end
      end
    end)
  end

  local function getSelfUid()
    local okU, uid = pcall(function()
      local r = (N and N.CRoleInfoManager and N.CRoleInfoManager.instance:GetMasterRoleInfo())
                or (GS.CRoleInfoManager and GS.CRoleInfoManager.instance:GetMasterRoleInfo())
      if r ~= nil then return r.playerUllUID end
      return 0
    end)
    if okU and uid ~= nil then return uid end
    return 0
  end

  local function getNet()
    if N ~= nil and N.NetworkModule ~= nil and N.NetworkModule.instance ~= nil then
      MatchScoutRuntime.dbgNet = 'N'   -- [DBG] dùng N.NetworkModule (bọc Lua, 4-arg callback chạy)
      return N.NetworkModule.instance
    end
    -- [DBG] N thiếu → tụt CS thô (2-arg, callback mất). Ghi lý do N thiếu.
    MatchScoutRuntime.dbgNet = (N == nil) and 'CS(Nnil)' or ((N.NetworkModule == nil) and 'CS(NMnil)' or 'CS(NInil)')
    local okN, inst = pcall(function()
      return CS.Assets.Scripts.Framework.NetworkModule.instance
    end)
    if okN and inst ~= nil then return inst end
    MatchScoutRuntime.dbgNet = 'netnil'
    return nil
  end

  local function getCsNet()
    local okN, inst = pcall(function()
      return CS.Assets.Scripts.Framework.NetworkModule.instance
    end)
    if okN and inst ~= nil then return inst end
    return nil
  end

  local function dumpKeys(tbl, prefix)
    if tbl == nil then return prefix .. '=nil' end
    if type(tbl) ~= 'table' then return prefix .. '=' .. type(tbl) end
    local ks = {}
    for k, _ in pairs(tbl) do
      table.insert(ks, tostring(k))
      if #ks >= 8 then break end
    end
    return prefix .. '{' .. table.concat(ks, ',') .. '}'
  end

  local function handleDetailPkg(rsp, fallbackKey)
    MatchScoutRuntime.cbFired = (MatchScoutRuntime.cbFired or 0) + 1  -- [DBG] callback detail có fire? recv=0 ⟺ cb=0 = callback ko chạy
    MatchScoutRuntime.recvCount = (MatchScoutRuntime.recvCount or 0) + 1
    local resolvedKey = fallbackKey
    local okCb, cbErr = pcall(function()
      local body = pick(rsp, 'PkgData', 'stPkgData') or rsp
      local drsp = pick(body, 'GetAcntDetailInfoRsp', 'stGetAcntDetailInfoRsp')
      if drsp == nil then
        MatchScoutRuntime.lastErr = '[E05_DRSP] ' .. dumpKeys(body, 'body')
        return
      end
      local det = pick(drsp, 'AcntDetail', 'stAcntDetail') or drsp
      local info = pick(det, 'OfSucc', 'stOfSucc', 'Succ') or det
      if info ~= nil then
        local uidVal = pick(info, 'Uid', 'ullUid')
        if uidVal ~= nil and tostring(uidVal) ~= '0' then
          resolvedKey = tostring(uidVal)
        end
        pcall(function()
          if MatchScoutRuntime.tempProf == nil then
            MatchScoutRuntime.tempProf = GS.CPlayerProfile()
          end
          MatchScoutRuntime.tempProf:ConvertServerDetailData(info)
          harvestFromProfile(MatchScoutRuntime.tempProf, resolvedKey)
        end)
        if resolvedKey ~= nil then
          local entry = MatchScoutRuntime.cache[resolvedKey] or {}
          MatchScoutRuntime.cache[resolvedKey] = entry
          local nm = readBytesToString(pick(info, 'AcntName', 'szAcntName', 'Name'))
          if nm ~= '' then entry.name = nm end
          local gr = tonumber(pick(info, 'GradeOfRank', 'bGradeOfRank', 'ShowGradeOfRank') or 0) or 0
          local rc = tonumber(pick(info, 'CurClassOfRank', 'dwCurClassOfRank') or 0) or 0
          if gr > 0 then entry.grade = gr end
          if rc > 0 then entry.rankClass = rc end
          local ri = pick(info, 'RankInfo', 'stRankInfo')
          if ri ~= nil then
            local mmrVal = tonumber(pick(ri, 'MMR', 'iMMR') or 0) or 0
            local tfVal = tonumber(pick(ri, 'TotalFightCnt', 'dwTotalFightCnt') or 0) or 0
            local twVal = tonumber(pick(ri, 'TotalWinCnt', 'dwTotalWinCnt') or 0) or 0
            local lsVal = tonumber(pick(ri, 'ContinuousLose', 'dwContinuousLose') or 0) or 0
            local scVal = tonumber(pick(ri, 'Score', 'dwScore') or 0) or 0
            if mmrVal > 0 then entry.mmr = mmrVal end
            if tfVal > 0 then
              entry.totalFights = tfVal
              entry.totalWins = twVal
            end
            if lsVal >= 0 then entry.loseStreak = lsVal end
            if scVal > 0 and (entry.rankClass == nil or entry.rankClass == 0) then
              entry.rankClass = scVal
            end
          end
          if (entry.grade == nil or entry.grade == 0) and (entry.name == nil or entry.name == '') then
            MatchScoutRuntime.lastErr = '[E05_INFO] ' .. dumpKeys(info, 'info')
          end
          entry.detailDone = true
        end
      end
    end)
    if not okCb then MatchScoutRuntime.lastErr = '[E05_RSP2607] ' .. tostring(cbErr) end
    if resolvedKey ~= nil then
      local entry = MatchScoutRuntime.cache[resolvedKey] or {}
      entry.detailDone = true
      MatchScoutRuntime.cache[resolvedKey] = entry
      if MatchScoutRuntime.activeDetailKey == resolvedKey then
        MatchScoutRuntime.activeDetailKey = nil
      end
    end
  end

  local function handleHistoryPkg(rsp, fallbackKey)
    MatchScoutRuntime.recvCount = (MatchScoutRuntime.recvCount or 0) + 1
    local resolvedKey = fallbackKey
    local okCb, cbErr = pcall(function()
      local body = pick(rsp, 'PkgData', 'stPkgData') or rsp
      local hrsp = pick(body, 'FightHistoryListRsp', 'stFightHistoryListRsp')
      if hrsp == nil then
        MatchScoutRuntime.lastErr = '[E07_HRSP] ' .. dumpKeys(body, 'body')
        return
      end
      local rd = pick(hrsp, 'RecordDetail', 'stRecordDetail') or hrsp
      local failCode = tonumber(pick(rd, 'Fail', 'chFail') or 0) or 0
      if failCode ~= 0 then
        if resolvedKey ~= nil then
          local entry = MatchScoutRuntime.cache[resolvedKey] or {}
          entry.historyHidden = true
          MatchScoutRuntime.cache[resolvedKey] = entry
        end
        return
      end
      local succ = (rd ~= nil) and (pick(rd, 'Succ', 'stSucc', 'OfSucc') or rd) or nil
      if succ ~= nil then
        local uidVal = pick(succ, 'Uid', 'ullUid')
        if uidVal ~= nil and tostring(uidVal) ~= '0' then
          resolvedKey = tostring(uidVal)
        end
        if resolvedKey ~= nil then
          local entry = MatchScoutRuntime.cache[resolvedKey] or {}
          MatchScoutRuntime.cache[resolvedKey] = entry
          local rl = pick(succ, 'RecordList', 'stRecordList') or succ
          local recList = pick(rl, 'Record', 'astRecord', 'RecordList')
          if recList ~= nil then
            local validMatches = {}
            local processRec = function(rec)
              if rec == nil then return end
              local startTime = tonumber(pick(rec, 'GameStartTime', 'dwGameStartTime') or 0) or 0
              if startTime <= 0 then return end
              local winCamp = tonumber(pick(rec, 'WinCamp', 'bWinCamp') or 0) or 0
              local pList = pick(rec, 'PlayerFightData', 'astPlayerFightData')
              local pCamp = 0
              local checkPd = function(pd)
                if pd == nil then return false end
                local u1 = pick(pd, 'PlayerUid', 'ullPlayerUid', 'Uid')
                local u2 = pick(pd, 'RealAcntUid', 'ullRealAcntUid')
                local u3 = pick(pd, 'MirrorUid', 'ullMirrorUid')
                if (u1 ~= nil and tostring(u1) == resolvedKey) or
                   (u2 ~= nil and tostring(u2) == resolvedKey) or
                   (u3 ~= nil and tostring(u3) == resolvedKey) then
                  pCamp = tonumber(pick(pd, 'PlayerCamp', 'bPlayerCamp') or 0) or 0
                  if entry.name == nil or entry.name == '' then
                    local pnm = readBytesToString(pick(pd, 'PlayerName', 'szPlayerName', 'Name'))
                    if pnm ~= '' then entry.name = pnm end
                  end
                  return true
                end
                return false
              end
              if pList ~= nil then
                if type(pList) == 'table' then
                  for _, pd in ipairs(pList) do
                    if checkPd(pd) then break end
                  end
                else
                  local pn = tonumber(rec.bPlayerCnt or rec.PlayerCnt or pList.Length or #pList or 0) or 0
                  if pn <= 0 or pn > 10 then pn = tonumber(pList.Length or #pList or 0) or 0 end
                  for j = 0, pn - 1 do
                    if checkPd(pList[j]) then break end
                  end
                end
              end
              if pCamp > 0 and winCamp > 0 then
                table.insert(validMatches, {
                  startTime = startTime,
                  won = (pCamp == winCamp),
                })
              end
            end
            if type(recList) == 'table' then
              for _, rec in ipairs(recList) do processRec(rec) end
            else
              local n = tonumber(recList.Length or #recList or 0) or 0
              for i = 0, n - 1 do processRec(recList[i]) end
            end
            if #validMatches > 0 then
              table.sort(validMatches, function(a, b)
                return a.startTime > b.startTime
              end)
              local total = #validMatches
              local wins = 0
              local streak = 0
              local streakBroken = false
              for _, m in ipairs(validMatches) do
                if m.won then
                  wins = wins + 1
                  streakBroken = true
                elseif not streakBroken then
                  streak = streak + 1
                end
              end
              entry.recentWinRate = math.floor((wins * 100 / total) + 0.5)
              entry.recentLoseStreak = streak
            elseif entry.recentLoseStreak == nil then
              entry.recentLoseStreak = 0
            end
          end
        end
      end
    end)
    if not okCb then MatchScoutRuntime.lastErr = '[E07_RSP1442] ' .. tostring(cbErr) end
    if resolvedKey ~= nil then
      local entry = MatchScoutRuntime.cache[resolvedKey] or {}
      entry.historyDone = true
      MatchScoutRuntime.cache[resolvedKey] = entry
      if MatchScoutRuntime.activeHistoryKey == resolvedKey then
        MatchScoutRuntime.activeHistoryKey = nil
      end
    end
  end

  local function queryPlayerDetail(uid, worldId)
    local key = tostring(uid)
    local now = os.clock()
    if MatchScoutRuntime.activeDetailKey ~= nil then
      if now - (MatchScoutRuntime.activeDetailTime or 0) < 1.2 then return end
      local oldEntry = MatchScoutRuntime.cache[MatchScoutRuntime.activeDetailKey] or {}
      oldEntry.detailDone = true
      MatchScoutRuntime.cache[MatchScoutRuntime.activeDetailKey] = oldEntry
      MatchScoutRuntime.activeDetailKey = nil
    end
    MatchScoutRuntime.cache[key] = MatchScoutRuntime.cache[key] or {}
    if MatchScoutRuntime.cache[key].detailDone then return end

    local net = getNet()
    local reqId = (M and M.CSID_GET_ACNT_DETAIL_INFO_REQ) or (CSID and CSID.CSID_GET_ACNT_DETAIL_INFO_REQ) or 2606
    local rspId = (M and (M.SCID_GET_ACNT_DETAIL_INFO_RSP or M.CSID_GET_ACNT_DETAIL_INFO_RSP))
                  or (CSID and (CSID.SCID_GET_ACNT_DETAIL_INFO_RSP or CSID.CSID_GET_ACNT_DETAIL_INFO_RSP))
                  or 2607
    -- [DBG] version mới: SendLobbyMsg = 2-arg (ko callback). Kiểm tra API thay thế có callable từ Lua ko.
    pcall(function()
      local function hasM(obj, nm) local ok, v = pcall(function() return obj[nm] end); return (ok and v ~= nil) and '1' or '0' end
      MatchScoutRuntime.dbg = 'rsp=' .. tostring(rspId)
        .. ' sm=' .. hasM(net, 'SendLobbyMsg')
        .. ' reg=' .. hasM(net, 'RegisterLobbyMsgHandler')
        .. ' gmh=' .. hasM(net, 'GetMsgHandler')
    end)
    if net ~= nil then
      local okLua, luaErr = pcall(function()
        local pkg = net:CreateDefaultCSPKG(reqId, {
          GetAcntDetailInfoReq = {
            Uid = uid,
            LogicWorldId = worldId or 0,
          }
        })
        pcall(function()
          pkg.stPkgData.stGetAcntDetailInfoReq.ullUid = uid
          pkg.stPkgData.stGetAcntDetailInfoReq.iLogicWorldId = worldId or 0
        end)
        MatchScoutRuntime.activeDetailKey = key
        MatchScoutRuntime.activeDetailTime = now
        MatchScoutRuntime.sentCount = (MatchScoutRuntime.sentCount or 0) + 1
        net:SendLobbyMsg(pkg, false, rspId, function(rsp)
          handleDetailPkg(rsp, key)
        end)
      end)
      if okLua then return end
      MatchScoutRuntime.activeDetailKey = nil
      MatchScoutRuntime.lastErr = '[E04_LUA2606] ' .. tostring(luaErr)
    end

    local csNet = getCsNet()
    if csNet ~= nil then
      local okCs, csErr = pcall(function()
        local csPkg = CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG(reqId)
        local req = csPkg.stPkgData.stGetAcntDetailInfoReq
        req.ullUid = uid
        req.iLogicWorldId = worldId or 0
        MatchScoutRuntime.activeDetailKey = key
        MatchScoutRuntime.activeDetailTime = now
        MatchScoutRuntime.sentCount = (MatchScoutRuntime.sentCount or 0) + 1
        csNet:SendLobbyCSPkgMsg(csPkg, false)
      end)
      if okCs then return end
      MatchScoutRuntime.activeDetailKey = nil
      MatchScoutRuntime.lastErr = '[E04_CS2606] ' .. tostring(csErr)
    else
      MatchScoutRuntime.lastErr = '[E04_NET] NetworkModule=nil'
    end
  end

  local function queryPlayerHistory(uid, worldId)
    local key = tostring(uid)
    local now = os.clock()
    if MatchScoutRuntime.activeHistoryKey ~= nil then
      if now - (MatchScoutRuntime.activeHistoryTime or 0) < 1.2 then return end
      local oldEntry = MatchScoutRuntime.cache[MatchScoutRuntime.activeHistoryKey] or {}
      oldEntry.historyDone = true
      MatchScoutRuntime.cache[MatchScoutRuntime.activeHistoryKey] = oldEntry
      MatchScoutRuntime.activeHistoryKey = nil
    end
    MatchScoutRuntime.cache[key] = MatchScoutRuntime.cache[key] or {}
    if MatchScoutRuntime.cache[key].historyDone then return end

    local net = getNet()
    local reqId = (M and M.CSID_CMD_FIGHTHISTORYLIST_REQ) or (CSID and CSID.CSID_CMD_FIGHTHISTORYLIST_REQ) or 1441
    local rspId = (M and (M.SCID_CMD_FIGHTHISTORYLIST_RSP or M.CSID_CMD_FIGHTHISTORYLIST_RSP))
                  or (CSID and (CSID.SCID_CMD_FIGHTHISTORYLIST_RSP or CSID.CSID_CMD_FIGHTHISTORYLIST_RSP))
                  or 1442
    if net ~= nil then
      local okLua, luaErr = pcall(function()
        local pkg = net:CreateDefaultCSPKG(reqId, {
          FightHistoryListReq = {
            Uid = uid,
            LogicWorldID = worldId or 0,
          }
        })
        pcall(function()
          pkg.stPkgData.stFightHistoryListReq.ullUid = uid
          pkg.stPkgData.stFightHistoryListReq.dwLogicWorldID = worldId or 0
        end)
        MatchScoutRuntime.activeHistoryKey = key
        MatchScoutRuntime.activeHistoryTime = now
        MatchScoutRuntime.sentCount = (MatchScoutRuntime.sentCount or 0) + 1
        net:SendLobbyMsg(pkg, false, rspId, function(rsp)
          handleHistoryPkg(rsp, key)
        end)
      end)
      if okLua then return end
      MatchScoutRuntime.activeHistoryKey = nil
      MatchScoutRuntime.lastErr = '[E06_LUA1441] ' .. tostring(luaErr)
    end
  end

  local function clearMatchingFlags(ms)
    pcall(function()
      if GS.CMatchingSystem ~= nil then
        GS.CMatchingSystem.CurrBackToTeamState = 0
      end
    end)
    if ms ~= nil then
      pcall(function() ms.teamInfo = nil end)
      pcall(function() ms:Clear() end)
    end
  end

  function MatchScoutRuntime.cancelMatch(stage)
    -- stage: 'confirm' = đang ở hộp xác nhận ghép trận, 'herosel' = đang chọn tướng
    local ok, err = pcall(function()
      local net = getNet()
      local isHero = (stage == 'herosel')

      -- ── 1. Giai đoạn Hero Select: Thoát phòng chọn tướng & báo server ───────
      if isHero then
        pcall(function()
          if net ~= nil and CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG ~= nil then
            local pkg = CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG(1023)
            if pkg ~= nil and pkg.stPkgData ~= nil and pkg.stPkgData.stQuitMultGameReq ~= nil then
              pkg.stPkgData.stQuitMultGameReq.bManualQuit = 1
            end
            net:SendLobbyCSPkgMsg(pkg, false)
          end
        end)
        pcall(function()
          if net ~= nil and CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG ~= nil then
            local pkgRun = CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG(1086)
            net:SendLobbyCSPkgMsg(pkgRun, false)
          end
        end)
        pcall(function()
          local LL = CS.Assets.Scripts.GameLogic.LobbyLogic
          local inst = getInst(LL)
          if inst ~= nil then
            pcall(function() inst:ReqQuitMultiGame() end)
            pcall(function() inst:ReqMultiGameRunaway() end)
            pcall(function() inst.inMultiRoom = false end)
            pcall(function() inst.inMultiGame = false end)
          end
        end)
        pcall(function()
          local bs = getInst(GS.CHeroSelectBaseSystem)
          if bs ~= nil then
            pcall(function() bs:Clear() end)
            pcall(function() bs:CloseForm() end)
            pcall(function() bs.m_isInHeroSelectState = false end)
          end
        end)
        pcall(function()
          local bps = getInst(GS.CHeroSelectBanPickSystem)
          if bps ~= nil then
            pcall(function() bps:Clear() end)
            pcall(function() bps:CloseForm() end)
          end
        end)
        pcall(function()
          local ns = getInst(GS.CHeroSelectNormalSystem)
          if ns ~= nil then
            pcall(function() ns:Clear() end)
            pcall(function() ns:CloseForm() end)
          end
        end)
      else
        -- ── 2. Giai đoạn Confirm Box / Matching: Hủy tìm trận ────────────────
        pcall(function()
          if GS.CMatchingSystem ~= nil then
            GS.CMatchingSystem.ReqLeaveMatching(true)
          end
        end)
      end

      -- ── 3. Luôn thoát đội & gửi packet 2027 (CSID_LEAVE_TEAM) ─────────────
      pcall(function()
        if net ~= nil and CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG ~= nil then
          local pkgTeam = CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG(2027)
          net:SendLobbyCSPkgMsg(pkgTeam, false)
        end
      end)
      pcall(function()
        if GS.CMatchingSystem ~= nil then
          GS.CMatchingSystem.ReqLeaveTeam()
          GS.CMatchingSystem.CloseInMatchingForm(true)
        end
      end)
      local ms = getInst(GS.CMatchingSystem)
      if ms ~= nil then
        pcall(function() ms:CloseMatchingConfirm() end)
        pcall(function() ms:Clear() end)
        clearMatchingFlags(ms)
      end

      -- ── 4. Thoát & Dọn dẹp CRoomSystem ─────────────────────────────────────
      if GS.CRoomSystem ~= nil then
        pcall(function() GS.CRoomSystem.ForceClearSomeForm() end)
        local rs = getInst(GS.CRoomSystem)
        if rs ~= nil then
          pcall(function() rs:Clear() end)
          pcall(function() rs:CloseRoom() end)
        end
      end

      -- ── 5. Bắn các Event UI để cập nhật đồng bộ trạng thái sảnh ─────────────
      local function dispatchEv(id)
        pcall(function()
          local m1 = getInst(UI and UI.CUIEventManager)
          if m1 ~= nil then m1:DispatchUIEvent(id) end
        end)
        pcall(function()
          local m2 = getInst(UI and UI.OLDSYS_CUIEventManager)
          if m2 ~= nil then m2:DispatchUIEvent(id) end
        end)
      end
      if isHero then
        dispatchEv(2111) -- HeroSelect_ReqCloseForm
        dispatchEv(2112) -- HeroSelect_FormClose
        dispatchEv(2251) -- HeroSelect_BanPick_FormClose
      else
        dispatchEv(416)  -- Matching_ReqLeave
      end
      dispatchEv(413)    -- Matching_LeaveTeamOK
      dispatchEv(412)    -- Matching_LeaveTeam

      -- ── 6. Dọn dẹp Chat & Voice ───────────────────────────────────────────
      if GS.CChatUT ~= nil then
        pcall(function() GS.CChatUT.LeaveTeam() end)
        pcall(function() GS.CChatUT.LeaveRoom() end)
      end

      -- ── 7. Đóng riêng các Form Matching & HeroSelect an toàn ───────────────
      local function safeClose(mgr, path)
        if mgr == nil or path == nil or path == '' then return end
        pcall(function() mgr:CloseForm(path) end)
      end

      local function closeTargetForms(mgr)
        if mgr == nil then return end
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_INMATCHING)
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_CONFIRMBOX)
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_CONFIRMBOX_AUTOCHESS)
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_CONFIRMBOX_FiveCamp)
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_MULTI)
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_WAITING)
        safeClose(mgr, GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_SEARCH_ROOM)
        safeClose(mgr, 'UGUI/Form/System/PvP/Matching/Form_InMatching.prefab')
        safeClose(mgr, 'UGUI/Form/System/PvP/Matching/Form_MatchingConfirmBox.prefab')
        safeClose(mgr, 'UGUI/Form/System/PvP/Matching/Form_MultiMatching.prefab')
        safeClose(mgr, 'UGUI/Form/System/PvP/Matching/Form_Waiting.prefab')
        safeClose(mgr, 'UGUI/Form/System/PvP/Matching/Form_TemporarilyPartLeaveRoom.prefab')
        safeClose(mgr, 'UGUI/Form/System/PvP/Matching/Form_InviteWaitForMe.prefab')
        if isHero then
          safeClose(mgr, GS.CHeroSelectBanPickSystem and GS.CHeroSelectBanPickSystem.s_heroSelectFormPath)
          safeClose(mgr, GS.CHeroSelectNormalSystem and GS.CHeroSelectNormalSystem.s_heroSelectFormPath)
          safeClose(mgr, 'UGUI/Form/System/PvP/HeroSelect/Form_HeroSelect.prefab')
          safeClose(mgr, 'UGUI/Form/System/PvP/HeroSelect/Form_HeroSelect_BanPick.prefab')
          safeClose(mgr, 'UGUI/Form/System/Chat/Form_SelectChat_Normal.prefab')
          safeClose(mgr, 'UGUI/Form/System/Chat/Form_SelectChat_BanPick.prefab')
        end
        pcall(function() mgr:EnableInput() end)
      end

      closeTargetForms(getInst(UI and UI.OLDSYS_CUIManager))
      closeTargetForms(getInst(UI and UI.CUIManager))

      -- ── 8. Mở & refresh lại Sảnh chính (CLobbySystem) ──────────────────────
      local lobby = getInst(GS.CLobbySystem)
      if lobby ~= nil then
        pcall(function() lobby:OpenForm(false) end)
        pcall(function() lobby:LobbyRefresh() end)
        pcall(function() lobby:UnBlockLobbyClick() end)
      end
    end)
    if ok then
      return 'OK'
    else
      return 'ERR:' .. tostring(err)
    end
  end

  function MatchScoutRuntime.leaveTeamCleanup()
    -- Dọn dẹp trễ sau khi server xử lý xong việc thoát matching/chọn tướng
    pcall(function()
      local net = getNet()
      if net ~= nil and CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG ~= nil then
        pcall(function()
          local p = CS.Assets.Scripts.Framework.NetworkModule.CreateDefaultCSPKG(2027)
          net:SendLobbyCSPkgMsg(p, false)
        end)
      end

      if GS.CMatchingSystem ~= nil then
        pcall(function() GS.CMatchingSystem.ReqLeaveTeam() end)
        pcall(function() GS.CMatchingSystem.CloseInMatchingForm(true) end)
      end

      local ms = getInst(GS.CMatchingSystem)
      if ms ~= nil then
        pcall(function() ms:CloseMatchingConfirm() end)
        pcall(function() ms:Clear() end)
        clearMatchingFlags(ms)
      end

      local rs = getInst(GS.CRoomSystem)
      if rs ~= nil then
        pcall(function() rs:Clear() end)
        pcall(function() rs:CloseRoom() end)
      end

      local function closeLeftover(mgr)
        if mgr == nil then return end
        pcall(function() mgr:CloseForm(GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_INMATCHING) end)
        pcall(function() mgr:CloseForm(GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_MULTI) end)
        pcall(function() mgr:CloseForm(GS.CMatchingSystem and GS.CMatchingSystem.PATH_MATCHING_CONFIRMBOX) end)
        pcall(function() mgr:CloseForm('UGUI/Form/System/PvP/Matching/Form_InMatching.prefab') end)
        pcall(function() mgr:CloseForm('UGUI/Form/System/PvP/Matching/Form_MultiMatching.prefab') end)
        pcall(function() mgr:CloseForm('UGUI/Form/System/PvP/Matching/Form_MatchingConfirmBox.prefab') end)
        pcall(function() mgr:EnableInput() end)
      end
      closeLeftover(getInst(UI and UI.OLDSYS_CUIManager))
      closeLeftover(getInst(UI and UI.CUIManager))

      pcall(function()
        local m1 = getInst(UI and UI.CUIEventManager)
        if m1 ~= nil then m1:DispatchUIEvent(413) end
      end)
      pcall(function()
        local m2 = getInst(UI and UI.OLDSYS_CUIEventManager)
        if m2 ~= nil then m2:DispatchUIEvent(413) end
      end)

      local lobby = getInst(GS.CLobbySystem)
      if lobby ~= nil then
        pcall(function() lobby:LobbyRefresh() end)
        pcall(function() lobby:UnBlockLobbyClick() end)
      end
    end)
  end

  function MatchScoutRuntime.poll()
    local inConfirm = false
    local inHeroSel = false
    local confirmCount = 0
    local selfUid = getSelfUid()
    local selfKey = tostring(selfUid)
    harvestSystemProfiles(selfKey)

    pcall(function()
      local ms = getInst(GS.CMatchingSystem)
      if ms ~= nil then
        confirmCount = tonumber(ms.confirmPlayerNum or 0) or 0
        local uiMgr = getInst(UI and UI.OLDSYS_CUIManager) or getInst(UI and UI.CUIManager)
        if uiMgr ~= nil and GS.CMatchingSystem.PATH_MATCHING_CONFIRMBOX ~= nil then
          local f = uiMgr:GetForm(GS.CMatchingSystem.PATH_MATCHING_CONFIRMBOX)
          if f ~= nil then inConfirm = true end
        end
        if not inConfirm and ms.IsMatchSucess then
          inConfirm = true
        end
      end
    end)

    pcall(function()
      local hs = GS.CHeroSelectBaseSystem and GS.CHeroSelectBaseSystem.instance
      if hs ~= nil and hs.m_isInHeroSelectState then
        inHeroSel = true
      end
    end)

    -- Nếu đã vào Chọn tướng thì không còn ở Confirm Box nữa
    if inHeroSel then
      inConfirm = false
    end

    if not inConfirm and not inHeroSel then
      MatchScoutRuntime.matchKey = ''
      return 'STATE|0|0|0|' .. selfKey
    end

    local members = {}
    local seenUids = {}
    local myCamp = 1
    pcall(function()
      local rs = GS.CRoomSystem.instance
      local room = rs and rs.roomInfo
      if room ~= nil then
        local camps = {
          { idx = 1, enumVal = CS.CSProtocol.COM_PLAYERCAMP.COM_PLAYERCAMP_1 },
          { idx = 2, enumVal = CS.CSProtocol.COM_PLAYERCAMP.COM_PLAYERCAMP_2 },
        }
        for _, cp in ipairs(camps) do
          local lv = nil
          if room.GetMemberInfos ~= nil then
            local okLv, resLv = pcall(function() return room:GetMemberInfos(cp.enumVal) end)
            if okLv then lv = resLv end
          end
          if lv == nil and room.CampMemberList ~= nil then
            pcall(function() lv = room.CampMemberList[cp.idx] end)
          end
          if lv ~= nil then
            local cnt = lv.Count or 0
            for idx = 0, cnt - 1 do
              local m = lv[idx]
              if m ~= nil and m.ullUid ~= nil and tostring(m.ullUid) ~= '0' then
                local uKey = tostring(m.ullUid)
                if not seenUids[uKey] then
                  seenUids[uKey] = true
                  local cVal = tonumber(m.camp or cp.idx) or cp.idx
                  if uKey == selfKey then myCamp = cVal end
                  local seasonWr = -1
                  local stdWr = -1
                  pcall(function()
                    local hls = m.heroLaneStats
                    if hls ~= nil and hls.astLaneStatsList ~= nil then
                      local nL = tonumber(hls.bLaneStatsNum or 0) or 0
                      local sWin = 0
                      local sLose = 0
                      local stdWin = 0
                      local stdLose = 0
                      for li = 0, nL - 1 do
                        local lsObj = hls.astLaneStatsList[li]
                        if lsObj ~= nil then
                          sWin = sWin + (tonumber(lsObj.dwSeasonLadderWinNum or 0) or 0) + (tonumber(lsObj.dwSeasonMasterWinNum or 0) or 0)
                          sLose = sLose + (tonumber(lsObj.dwSeasonLadderLoseNum or 0) or 0) + (tonumber(lsObj.dwSeasonMasterLoseNum or 0) or 0)
                          stdWin = stdWin + (tonumber(lsObj.dwSTDWinNum or 0) or 0)
                          stdLose = stdLose + (tonumber(lsObj.dwSTDLoseNum or 0) or 0)
                        end
                      end
                      if sWin + sLose > 0 then
                        seasonWr = math.floor((sWin * 100 / (sWin + sLose)) + 0.5)
                      end
                      if stdWin + stdLose > 0 then
                        stdWr = math.floor((stdWin * 100 / (stdWin + stdLose)) + 0.5)
                      end
                    end
                  end)
                  table.insert(members, {
                    uid = m.ullUid,
                    key = uKey,
                    worldId = tonumber(m.iLogicWorldID or 0) or 0,
                    camp = cVal,
                    name = safeStr(m.MemberName),
                    seasonWr = seasonWr,
                    stdWr = stdWr,
                  })
                end
              end
            end
          end
        end
      end
    end)

    -- Fallback nếu CampMemberList chưa có lúc mới hiện Tổ hợp thành công: đọc matchSucessPlayersType
    if #members == 0 then
      pcall(function()
        local ms = GS.CMatchingSystem.instance
        local mp = ms and ms.matchSucessPlayersType
        if mp ~= nil then
          local e = mp:GetEnumerator()
          local idxFallback = 0
          while e:MoveNext() do
            local kv = e.Current
            local uidVal = kv.Key
            if uidVal ~= nil and tostring(uidVal) ~= '0' then
              local uKey = tostring(uidVal)
              if not seenUids[uKey] then
                seenUids[uKey] = true
                local campGuess = (idxFallback < 5) and 1 or 2
                if uKey == selfKey then myCamp = campGuess end
                table.insert(members, {
                  uid = uidVal,
                  key = uKey,
                  worldId = 0,
                  camp = campGuess,
                  name = '',
                })
                idxFallback = idxFallback + 1
              end
            end
          end
        end
      end)
    end

    -- [DBG] đẩy chẩn đoán lên thanh lỗi card: cb=callback detail đã fire?/recv; dbg=rsp+API fix sẵn ko.
    --   Kỳ vọng: cb=0 (callback ko fire = đúng bug) + reg=1 gmh=1 (API fix gọi được từ Lua).
    do
      local re = safeStr(MatchScoutRuntime.lastErr)
      MatchScoutRuntime.lastErr = 'DBG cb=' .. tostring(MatchScoutRuntime.cbFired or 0)
        .. ' rA=' .. tostring(MatchScoutRuntime.recvAny or 0)   -- [DBG] tổng tin Lua nhận qua RegisterLuaRecvHandler (>0 = cơ chế chạy)
        .. ' ' .. tostring(MatchScoutRuntime.dbgLua or '?')     -- lua+ = đăng ký ok
        .. ' net=' .. tostring(MatchScoutRuntime.dbgNet or '?')
        .. ((re:sub(1, 1) == '[') and (' | ' .. re) or '')
    end

    local lines = {
      'STATE|' .. (inConfirm and '1' or '0') .. '|' .. (inHeroSel and '1' or '0') .. '|' .. tostring(confirmCount) .. '|' .. selfKey .. '|' .. tostring(myCamp) .. '|' .. tostring(MatchScoutRuntime.sentCount or 0) .. '|' .. tostring(MatchScoutRuntime.recvCount or 0) .. '|' .. safeStr(MatchScoutRuntime.lastErr)
    }

    -- Ưu tiên tải thông tin bên ĐỊCH trước (để hiện Tên + Rank địch ngay), sau đó mới tới Đồng đội
    local orderedMembers = {}
    for _, mb in ipairs(members) do
      if mb.camp ~= myCamp then table.insert(orderedMembers, mb) end
    end
    for _, mb in ipairs(members) do
      if mb.camp == myCamp then table.insert(orderedMembers, mb) end
    end

    local reqBudget = 2
    for _, mb in ipairs(orderedMembers) do
      local c = MatchScoutRuntime.cache[mb.key] or {}
      if not c.detailDone and reqBudget > 0 then
        queryPlayerDetail(mb.uid, mb.worldId)
        reqBudget = reqBudget - 1
      end
      if not c.historyDone and reqBudget > 0 then
        queryPlayerHistory(mb.uid, mb.worldId)
        reqBudget = reqBudget - 1
      end
    end

    for _, mb in ipairs(members) do
      local c = MatchScoutRuntime.cache[mb.key] or {}

      local nm = mb.name
      if nm == '' and c.name ~= nil then nm = c.name end
      if nm == '' then nm = 'Player' end

      local wr = -1
      if c.recentWinRate ~= nil then
        wr = c.recentWinRate
      elseif c.seasonWinRate ~= nil and c.seasonWinRate >= 0 then
        wr = c.seasonWinRate
      elseif mb.seasonWr ~= nil and mb.seasonWr >= 0 then
        wr = mb.seasonWr
      elseif c.totalFights ~= nil and c.totalFights > 0 and c.totalWins ~= nil then
        wr = math.floor((c.totalWins * 100 / c.totalFights) + 0.5)
      elseif mb.stdWr ~= nil and mb.stdWr >= 0 then
        wr = mb.stdWr
      elseif c.careerWinRate ~= nil and c.careerWinRate >= 0 then
        wr = c.careerWinRate
      end

      local ls = -1
      if c.recentLoseStreak ~= nil then
        ls = c.recentLoseStreak
      elseif c.loseStreak ~= nil then
        ls = c.loseStreak
      end

      local mmr = tonumber(c.mmr or 0) or 0
      local grade = tonumber(c.grade or 0) or 0
      local rClass = tonumber(c.rankClass or 0) or 0

      table.insert(lines, string.format(
        'P|%s|%d|%d|%s|%d|%d|%d|%d|%d|%d|%d',
        mb.key, mb.worldId, mb.camp, nm, mmr, grade, rClass, wr, ls,
        c.detailDone and 1 or 0, c.historyDone and 1 or 0
      ))
    end

    return table.concat(lines, '\n')
  end
end)
if not ok then return 'ERR:' .. tostring(err) end
return 'OK'
