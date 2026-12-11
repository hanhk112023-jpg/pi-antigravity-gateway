local installationSucceeded, installationResult = pcall(function()

  local COMPLAINT_RESULT_NAMES = {
    [0]     = 'Succ',
    [93650] = 'Fail',
    [93651] = 'CntLimit',
    [93652] = 'Timeout',
    [93653] = 'OutOfGame',
    [93654] = 'NewbieProtect',
    [93703] = 'FailMarked',
  }

  local COMPLAINT_REASON_NAMES = {
    [1]='Guaji', [2]='Song', [3]='Xiaoji', [4]='Maren', [5]='Yanyuan',
    [6]='Gua', [7]='Hangup', [8]='NotLogin', [9]='Unconfirm',
    [10]='SettleDel', [11]='SettleAdd', [12]='OutGame', [13]='Recovery',
    [14]='Abuses', [15]='EvilPlayer', [16]='Butuan', [17]='XiaojiSelectHero',
    [18]='Qita', [19]='NotSelectAsPreselect', [20]='LowLevel', [21]='OutOfBattle',
    [22]='RecoveryReturnAcnt', [23]='RecoveryNewAcnt',
    [26]='EmailWarnPunish', [28]='XiaojiWarn',
  }

  local function formatValueName(namesByIdentifier, identifier)
    if identifier == nil then return 'nil' end
    local valueName = namesByIdentifier[identifier]
    if valueName then return valueName .. '(' .. identifier .. ')' end
    return tostring(identifier)
  end

  if ComplaintMonitorRuntime == nil then
    ComplaintMonitorRuntime = {
      pendingRecords = {},
      pendingReporterIdentifier = 0,
      accountIdentifier = 0,
      accountWorldIdentifier = 0,
      sentRequestCount = 0,
      receivedResponseCount = 0,
      errorMessage = '',
      gameReportPauseCount = 0,
      accountGeneration = 0,
    }
  end

  function ComplaintMonitorRuntime.resetForAccount(accountIdentifier, worldIdentifier)
    ComplaintMonitorRuntime.accountGeneration = (ComplaintMonitorRuntime.accountGeneration or 0) + 1
    ComplaintMonitorRuntime.previousAccountIdentifier = ComplaintMonitorRuntime.accountIdentifier
    ComplaintMonitorRuntime.accountIdentifier = accountIdentifier
    ComplaintMonitorRuntime.accountWorldIdentifier = worldIdentifier
    ComplaintMonitorRuntime.pendingRecords = {}
    ComplaintMonitorRuntime.pendingReporterIdentifier = 0
    ComplaintMonitorRuntime.activeReporterIdentifier = 0
    ComplaintMonitorRuntime.sentRequestCount = 0
    ComplaintMonitorRuntime.receivedResponseCount = 0
    ComplaintMonitorRuntime.errorMessage = ''
    ComplaintMonitorRuntime.gameReportPauseCount = 0
    ComplaintMonitorRuntime.pendingRequest = nil
    ComplaintMonitorRuntime.baselineByReporter = {}
  end

  function ComplaintMonitorRuntime.refreshAccount()
    local accountLookupSucceeded, accountIdentifier, worldIdentifier = pcall(function()
      local roleInformation = N.CRoleInfoManager.instance:GetMasterRoleInfo()
      if roleInformation ~= nil then
        return roleInformation.playerUllUID, roleInformation.logicWorldID
      end
    end)
    if not accountLookupSucceeded then ComplaintMonitorRuntime.errorMessage = 'vai' end
    if not accountLookupSucceeded or accountIdentifier == nil or accountIdentifier == 0 then
      return false
    end
    if ComplaintMonitorRuntime.accountIdentifier == 0 then
      ComplaintMonitorRuntime.resetForAccount(accountIdentifier, worldIdentifier)
      return true, true, 0, accountIdentifier
    end
    if not ComplaintMonitorRuntime.identifiersMatch(ComplaintMonitorRuntime.accountIdentifier, accountIdentifier) then
      local previousAccountIdentifier = ComplaintMonitorRuntime.accountIdentifier
      ComplaintMonitorRuntime.resetForAccount(accountIdentifier, worldIdentifier)
      return true, true, previousAccountIdentifier, accountIdentifier
    end
    ComplaintMonitorRuntime.accountWorldIdentifier = worldIdentifier
    return true, false, ComplaintMonitorRuntime.accountIdentifier, accountIdentifier
  end

  function ComplaintMonitorRuntime.formatIdentifier(identifier)
    return tostring(identifier or 0)
  end

  function ComplaintMonitorRuntime.identifiersMatch(firstIdentifier, secondIdentifier)
    return firstIdentifier ~= nil and secondIdentifier ~= nil and
           ComplaintMonitorRuntime.formatIdentifier(firstIdentifier) == ComplaintMonitorRuntime.formatIdentifier(secondIdentifier)
  end

  function ComplaintMonitorRuntime.collectComplaintRecords(responseMessage, reporterIdentifier, baselineOnly)
    local response = responseMessage.PkgData.ComplaintRecordRsp
    if response == nil then return false end

    local resultInformation = response.ResultInfo
    if resultInformation ~= nil and resultInformation.ResultId ~= nil and resultInformation.ResultId ~= 0 then
      ComplaintMonitorRuntime.errorMessage = 'rs' .. tostring(resultInformation.ResultId)
      return false
    end

    local complaintRecords = response.RecordList
    if complaintRecords == nil then return true end

    for recordIndex, complaintRecord in ipairs(complaintRecords) do
      if complaintRecord.BeComplaintUid ~= nil and
         ComplaintMonitorRuntime.identifiersMatch(complaintRecord.BeComplaintUid, ComplaintMonitorRuntime.accountIdentifier) then

        local rawReasonNames = ''
        if complaintRecord.ClientReasonArray ~= nil then
          for reasonIndex, reasonIdentifier in ipairs(complaintRecord.ClientReasonArray) do
            rawReasonNames = rawReasonNames .. formatValueName(COMPLAINT_REASON_NAMES, reasonIdentifier) .. ','
          end
        end

        if rawReasonNames == '' then rawReasonNames = 'Không rõ' end
        local displayReasons = '' pcall(function()
          local complaintSystem = package.loaded['AOV.Complaint.ComplaintSys']
          if complaintSystem ~= nil and complaintSystem.GetComplaintTitle ~= nil and
             complaintRecord.ClientReasonArray ~= nil then
            local reasonCount = tonumber(complaintRecord.ClientReasonArrayNum) or
                                #complaintRecord.ClientReasonArray
            local translatedTitle = complaintSystem.GetComplaintTitle(complaintRecord.ClientReasonArray, reasonCount)
            if type(translatedTitle) == 'string' then
              displayReasons = string.gsub(translatedTitle, '[|\r\n]', ' ')
            end
          end
        end)
        if displayReasons == '' and complaintRecord.ClientReasonArray ~= nil then
          pcall(function()
            local complaintRules = N.GameDataMgr.instance.resComplaintRule
            local translatedTitles = {}
            for reasonIndex, reasonIdentifier in ipairs(complaintRecord.ClientReasonArray) do
              local complaintRule = complaintRules and complaintRules[reasonIdentifier]
              local translatedTitle = complaintRule and complaintRule.ReportTitle and T(complaintRule.ReportTitle)
              translatedTitles[#translatedTitles + 1] = type(translatedTitle) == 'string' and translatedTitle ~= '' and translatedTitle or tostring(reasonIdentifier)
            end
            displayReasons = string.gsub(table.concat(translatedTitles, ', '), '[|\r\n]', ' ')
          end)
        end
        if displayReasons == '' then displayReasons = rawReasonNames end

        local gameStartTime = 0
        if complaintRecord.GameBriefInfo ~= nil and complaintRecord.GameBriefInfo.GameStartTime ~= nil then
          gameStartTime = complaintRecord.GameBriefInfo.GameStartTime
        end

        local maximumCheatCount, creditChangeType = 0, 0 pcall(function()
          local complaintTypeValues = complaintRecord.ComplainTypeValueList
          if complaintTypeValues ~= nil then
            for valueIndex, complaintTypeValue in ipairs(complaintTypeValues) do
              local cheatCount = complaintTypeValue.BeComplaintCheatCount or 0
              if cheatCount > maximumCheatCount then maximumCheatCount = cheatCount end
              local currentCreditChangeType = complaintTypeValue.ChgCreditType or 0
              if currentCreditChangeType ~= 0 then creditChangeType = currentCreditChangeType end
            end
          end
        end)

        ComplaintMonitorRuntime.pendingRecords[#ComplaintMonitorRuntime.pendingRecords + 1] = string.format('%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s',
            baselineOnly and 'B' or 'R',
            ComplaintMonitorRuntime.formatIdentifier(reporterIdentifier),
            ComplaintMonitorRuntime.formatIdentifier(complaintRecord.BeComplaintUid),
            ComplaintMonitorRuntime.formatIdentifier(ComplaintMonitorRuntime.accountIdentifier),
            tostring(gameStartTime),
            rawReasonNames,
            tostring(complaintRecord.DelCreditValue or 0),
            tostring(complaintRecord.DelBehaviorValue or 0),
            formatValueName(COMPLAINT_RESULT_NAMES, complaintRecord.Result),
            tostring(maximumCheatCount),
            tostring(complaintRecord.LeftCreditValue or 0),
            tostring(complaintRecord.PassiveEmailWarnCnt or 0),
            formatValueName(COMPLAINT_REASON_NAMES, creditChangeType),
            displayReasons)
      end
    end
    return true
  end

  function ComplaintMonitorRuntime.wrapGameReportRequest()
    if ComplaintMonitorRuntime.reportWrapperInstalled then return end
    pcall(function()
      local complaintSystem = package.loaded['AOV.Complaint.ComplaintSys']
      if complaintSystem == nil or complaintSystem.SendComplantRecord == nil then return end

      if ComplaintMonitorRuntime.reportWrapper == nil then
        ComplaintMonitorRuntime.reportWrapper = function(...)
          ComplaintMonitorRuntime.pendingReporterIdentifier = 0
          ComplaintMonitorRuntime.pendingRequest = nil
          ComplaintMonitorRuntime.gameReportPauseCount = 3
          return ComplaintMonitorRuntime.originalSendComplaintRecord(...)
        end
      end

      if complaintSystem.SendComplantRecord ~= ComplaintMonitorRuntime.reportWrapper then
        ComplaintMonitorRuntime.originalSendComplaintRecord = complaintSystem.SendComplantRecord
        complaintSystem.SendComplantRecord = ComplaintMonitorRuntime.reportWrapper
      end
      ComplaintMonitorRuntime.reportWrapperInstalled = true
    end)
  end

  function ComplaintMonitorRuntime.handleComplaintResponse(responseMessage, request)
    if request.completed or request.generation ~= ComplaintMonitorRuntime.accountGeneration then return end
    request.completed = true
    if ComplaintMonitorRuntime.pendingRequest == request then
      ComplaintMonitorRuntime.pendingRequest = nil
      ComplaintMonitorRuntime.pendingReporterIdentifier = 0
    end
    ComplaintMonitorRuntime.receivedResponseCount = ComplaintMonitorRuntime.receivedResponseCount + 1 if (ComplaintMonitorRuntime.gameReportPauseCount or 0) > 0 then return end

    local recordReadSucceeded, recordsCollected = pcall(
      ComplaintMonitorRuntime.collectComplaintRecords, responseMessage,
      request.reporterIdentifier, request.baselineOnly)
    if not recordReadSucceeded then
      ComplaintMonitorRuntime.errorMessage = 'doc:' .. tostring(recordsCollected)
    elseif recordsCollected then
      ComplaintMonitorRuntime.baselineByReporter[request.reporterKey] = true
    end
  end

  function ComplaintMonitorRuntime.requestComplaintHistory(reporterIdentifier, worldIdentifier)
    local accountReady, accountChanged = ComplaintMonitorRuntime.refreshAccount()
    if not accountReady then return '0' end
    if accountChanged then return '4' end
    ComplaintMonitorRuntime.wrapGameReportRequest()

    if (ComplaintMonitorRuntime.gameReportPauseCount or 0) > 0 then
      ComplaintMonitorRuntime.gameReportPauseCount = ComplaintMonitorRuntime.gameReportPauseCount - 1
      return '2'
    end
    if ComplaintMonitorRuntime.pendingRequest ~= nil then return '3' end

    ComplaintMonitorRuntime.baselineByReporter = ComplaintMonitorRuntime.baselineByReporter or {}
    local reporterKey = ComplaintMonitorRuntime.formatIdentifier(reporterIdentifier)
    local request = {
      reporterIdentifier = reporterIdentifier,
      reporterKey = reporterKey,
      baselineOnly = not ComplaintMonitorRuntime.baselineByReporter[reporterKey],
      generation = ComplaintMonitorRuntime.accountGeneration or 0,
      pollCount = 0,
    }
    local requestSucceeded = pcall(function()
      local networkModule = N.NetworkModule.instance
      local requestFields = {
        ComplaintRecordReq = { Uid = reporterIdentifier, LogicWorldID = worldIdentifier }
      }
      local requestPacket = networkModule:CreateDefaultCSPKG(M.CSID_CMD_COMPLAINT_RECORD_REQ, requestFields)
      ComplaintMonitorRuntime.pendingRequest = request
      ComplaintMonitorRuntime.pendingReporterIdentifier = reporterIdentifier networkModule:SendLobbyMsg(requestPacket, false, M.CSID_CMD_COMPLAINT_RECORD_RSP,
        function(responseMessage)
          ComplaintMonitorRuntime.handleComplaintResponse(responseMessage, request)
        end)
    end)

    if not requestSucceeded then
      request.completed = true
      if ComplaintMonitorRuntime.pendingRequest == request then
        ComplaintMonitorRuntime.pendingRequest = nil
        ComplaintMonitorRuntime.pendingReporterIdentifier = 0
      end
      return '0'
    end
    ComplaintMonitorRuntime.sentRequestCount = ComplaintMonitorRuntime.sentRequestCount + 1
    return '1'
  end

  function ComplaintMonitorRuntime.takePendingRecords()
    local request = ComplaintMonitorRuntime.pendingRequest
    if request ~= nil then
      request.pollCount = request.pollCount + 1
      if request.pollCount >= 20 then
        request.completed = true
        ComplaintMonitorRuntime.pendingRequest = nil
        ComplaintMonitorRuntime.pendingReporterIdentifier = 0
      end
    end

    if #ComplaintMonitorRuntime.pendingRecords == 0 then
      local status = string.format('#|%d|%d|%s|%s',
        ComplaintMonitorRuntime.sentRequestCount,
        ComplaintMonitorRuntime.receivedResponseCount,
        tostring(ComplaintMonitorRuntime.pendingReporterIdentifier),
        ComplaintMonitorRuntime.errorMessage)
      ComplaintMonitorRuntime.errorMessage = ''
      return status
    end

    local records = table.concat(ComplaintMonitorRuntime.pendingRecords, '\n')
    ComplaintMonitorRuntime.pendingRecords = {}
    return records
  end

  return 'OK'
end)

if installationSucceeded then return installationResult end
return 'E:' .. tostring(installationResult)
