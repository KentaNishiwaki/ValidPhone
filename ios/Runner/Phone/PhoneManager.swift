// ValidPhone - SIP softphone for your own PBX
// Copyright (C) 2026 Valid Code Co., Ltd.
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU Affero General Public License as published
// by the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU Affero General Public License for more details.
//
// You should have received a copy of the GNU Affero General Public License
// along with this program.  If not, see <https://www.gnu.org/licenses/>.

//
//  PhoneManager.swift
//  ValidPhone
//
//  Owns the Linphone Core: account registration, calls and push.
//  It is created at app launch (before Flutter) so that a VoIP push that
//  wakes a killed app can be reported to CallKit immediately.
//

import Foundation
import AVFoundation
import UIKit
import linphonesw

/// Account settings entered by the user. Persisted by Linphone itself
/// (its config file in the app container) so that a push-woken app can
/// register without Flutter.
struct AccountSettings {
  var username: String
  var password: String
  var domain: String            // PBX host, optionally with :port
  var authUserId: String        // optional, empty = same as username
  var displayName: String       // optional
  var transport: String         // "udp" | "tcp" | "tls" (used when not via proxy)
  var usePushProxy: Bool        // register through our Flexisip proxy for push
  var proxyAddress: String      // e.g. "pbx.validcode.jp:5070"

  /// Flexisip listens on 5070 next to the PBX (see the verified server setup).
  static let defaultProxyPort = 5070

  /// "<SIP server host>:5070", used when the push relay field is left empty.
  static func defaultProxy(forDomain domain: String) -> String {
    let host = domain.components(separatedBy: ":").first ?? domain
    return host.isEmpty ? "" : "\(host):\(defaultProxyPort)"
  }

  init(dict: [String: Any]) {
    username = (dict["username"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    password = dict["password"] as? String ?? ""
    domain = (dict["domain"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    authUserId = (dict["authUserId"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    displayName = dict["displayName"] as? String ?? ""
    transport = (dict["transport"] as? String ?? "udp").lowercased()
    usePushProxy = dict["usePushProxy"] as? Bool ?? true
    let proxy = (dict["proxyAddress"] as? String ?? "").trimmingCharacters(in: .whitespaces)
    proxyAddress = proxy.isEmpty ? AccountSettings.defaultProxy(forDomain: domain) : proxy
  }
}

final class PhoneManager {
  static let shared = PhoneManager()

  /// Apple Developer Team ID of VALID CODE CO., LTD (pn-param = TEAMID.bundleid.voip)
  static let teamId = "K3R6HUBW68"

  /// REGISTER expiry for push relay accounts: 10 years, i.e. practically never.
  /// SIP has no "no expiry" value, and a phone used for e.g. nurse calls must
  /// still ring after being left untouched for a long time.
  /// iOS suspends the app soon after it leaves the screen, so it cannot
  /// refresh its registration while closed. With Linphone's default of
  /// 3600 s the PBX dropped the contact after about an hour and closed apps
  /// stopped ringing. Linphone's own iOS app uses a long expiry for the same
  /// reason. The PBX must accept it (FreePBX: extension > Advanced >
  /// Maximum Expiration, default 7200), and so must Flexisip
  /// (module::Registrar max-expires, default 86400). The shortest one wins.
  static let pushRegisterExpires = 315_360_000

  private(set) var core: Core!
  private var coreDelegate: CoreDelegate!
  let callKit = CallKitManager()

  /// The call currently shown to CallKit (MVP: one call at a time).
  var currentCall: Call?
  var speakerOn = false

  /// Sends events to Flutter (set by PhoneBridge). Safe to be nil.
  var eventSink: (([String: Any]) -> Void)?

  private init() {}

  static var sdkVersion: String { Core.getVersion }

  // MARK: - Start

  func start() {
    guard core == nil else { return }
    #if DEBUG
    LoggingService.Instance.logLevel = .Message
    #else
    LoggingService.Instance.logLevel = .Warning
    #endif

    let factory = Factory.Instance
    // A config file is required so that the account survives app restarts
    // (push wake from killed state).
    let configDir = factory.getConfigDir(context: nil)
    do {
      core = try factory.createCore(configPath: "\(configDir)/validphonerc", factoryConfigPath: "", systemContext: nil)
    } catch {
      NSLog("[ValidPhone] createCore failed: \(error)")
      return
    }
    core.callkitEnabled = true
    core.pushNotificationEnabled = true
    // Offer SRTP but still accept plain RTP (works with PBXes either way).
    try? core.setMediaencryption(newValue: .SRTP)
    core.mediaEncryptionMandatory = false
    core.setUserAgent(name: "ValidPhone", version: appVersion)

    callKit.manager = self
    coreDelegate = CoreDelegateStub(
      onCallStateChanged: { [weak self] core, call, state, message in
        self?.onCallStateChanged(call: call, state: state, message: message)
      },
      onCallLogUpdated: { [weak self] _, _ in
        self?.emitCallLogsChanged()
      },
      onAccountRegistrationStateChanged: { [weak self] core, account, state, message in
        self?.onRegistrationChanged(account: account, state: state, message: message)
      })
    core.addDelegate(delegate: coreDelegate)

    do { try core.start() } catch { NSLog("[ValidPhone] core.start failed: \(error)") }
    upgradePushAccountExpiry()

    // iOS suspends the app (and its SIP socket) shortly after it leaves the
    // screen. Incoming calls then arrive by VoIP push (push relay mode).
    // When the user comes back, re-register at once instead of waiting for
    // the next refresh, so the status and outgoing calls work immediately.
    NotificationCenter.default.addObserver(
      forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main
    ) { [weak self] _ in
      self?.onEnterForeground()
    }
  }

  /// Accounts saved by earlier builds registered for 3600 s or 7 days.
  /// Raise the expiry without asking the user to save the account again.
  private func upgradePushAccountExpiry() {
    for account in core.accountList {
      guard let params = account.params, params.pushNotificationAllowed,
            params.expires < PhoneManager.pushRegisterExpires,
            let newParams = params.clone() else { continue }
      newParams.expires = PhoneManager.pushRegisterExpires
      account.params = newParams
      NSLog("[ValidPhone] push account expiry raised to \(PhoneManager.pushRegisterExpires) s")
    }
  }

  private func onEnterForeground() {
    guard let core = core, core.defaultAccount != nil else { return }
    NSLog("[ValidPhone] foreground: refreshing registration")
    core.refreshRegisters()
    emitRegistration()
  }

  private var appVersion: String {
    Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
  }

  // MARK: - Account

  func saveAccount(_ s: AccountSettings) throws {
    guard !s.username.isEmpty, !s.domain.isEmpty else {
      throw NSError(domain: "ValidPhone", code: 1, userInfo: [NSLocalizedDescriptionKey: "ユーザー名とドメインは必須です"])
    }
    removeAccount()

    let factory = Factory.Instance
    let host = s.domain.components(separatedBy: ":").first ?? s.domain
    let authInfo = try factory.createAuthInfo(
      username: s.username, userid: s.authUserId, passwd: s.password,
      ha1: "", realm: "", domain: host)

    let params = try core.createAccountParams()
    let identity = try factory.createAddress(addr: "sip:\(s.username)@\(s.domain)")
    if !s.displayName.isEmpty { try? identity.setDisplayname(newValue: s.displayName) }
    try params.setIdentityaddress(newValue: identity)

    if s.usePushProxy {
      // Same layout as the verified test app: our Flexisip proxy is the
      // server/outbound proxy (TCP), which forwards to the customer's PBX.
      let proxy = try factory.createAddress(addr: "sip:\(s.proxyAddress)")
      try proxy.setTransport(newValue: .Tcp)
      try params.setServeraddress(newValue: proxy)
      params.outboundProxyEnabled = true
      params.pushNotificationAllowed = true
      params.remotePushNotificationAllowed = false
      params.pushNotificationConfig?.provider = PhoneManager.apnsProvider
      params.pushNotificationConfig?.teamId = PhoneManager.teamId
      params.expires = PhoneManager.pushRegisterExpires
    } else {
      // Direct registration to the PBX. No push: incoming calls only while
      // the app is running.
      let server = try factory.createAddress(addr: "sip:\(s.domain)")
      try server.setTransport(newValue: PhoneManager.transport(s.transport))
      try params.setServeraddress(newValue: server)
      params.outboundProxyEnabled = false
      params.pushNotificationAllowed = false
    }
    params.registerEnabled = true

    let account = try core.createAccount(params: params)
    core.addAuthInfo(info: authInfo)
    try core.addAccount(account: account)
    core.defaultAccount = account
    saveUiSettings(s)
  }

  /// Re-enter the password after an authentication failure.
  func updatePassword(_ password: String) {
    guard let account = core.defaultAccount,
          let identity = account.params?.identityAddress else { return }
    let username = identity.username ?? ""
    let domain = identity.domain ?? ""
    let existing = core.findAuthInfo(realm: "", username: username, sipDomain: domain)
    let userid = existing?.userid ?? ""
    if let existing = existing { core.removeAuthInfo(info: existing) }
    if let info = try? Factory.Instance.createAuthInfo(
      username: username, userid: userid, passwd: password, ha1: "", realm: "", domain: domain) {
      core.addAuthInfo(info: info)
    }
    account.refreshRegister()
  }

  func removeAccount() {
    for account in core.accountList { core.removeAccount(account: account) }
    core.clearAccounts()
    core.clearAllAuthInfo()
    UserDefaults.standard.removeObject(forKey: "accountUi")
  }

  /// Settings shown in the account screen (password excluded).
  func accountInfo() -> [String: Any]? {
    guard core.defaultAccount != nil,
          var ui = UserDefaults.standard.dictionary(forKey: "accountUi") else { return nil }
    ui["registration"] = registrationString(core.defaultAccount?.state ?? .None)
    ui["push"] = pushStatus()
    return ui
  }

  private func saveUiSettings(_ s: AccountSettings) {
    UserDefaults.standard.set([
      "username": s.username, "domain": s.domain, "authUserId": s.authUserId,
      "displayName": s.displayName, "transport": s.transport,
      "usePushProxy": s.usePushProxy, "proxyAddress": s.proxyAddress,
    ], forKey: "accountUi")
  }

  static func transport(_ s: String) -> TransportType {
    switch s { case "tcp": return .Tcp; case "tls": return .Tls; default: return .Udp }
  }

  /// "apns.dev" for builds signed with a development profile (Xcode / flutter run),
  /// "apns" for App Store / TestFlight builds.
  static var apnsProvider: String {
    guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
          let data = try? Data(contentsOf: url),
          let text = String(data: data, encoding: .isoLatin1) else { return "apns" }
    let compact = text.replacingOccurrences(of: "\\s", with: "", options: .regularExpression)
    return compact.contains("<key>aps-environment</key><string>development</string>") ? "apns.dev" : "apns"
  }

  private func onRegistrationChanged(account: Account, state: RegistrationState, message: String) {
    NSLog("[ValidPhone] registration \(state): \(message) contact=\(account.contactAddress?.asStringUriOnly() ?? "-") push=\(pushStatus())")
    var event: [String: Any] = [
      "type": "registration", "state": registrationString(state), "message": message, "push": pushStatus(),
    ]
    if state == .Failed, let error = account.errorInfo,
       error.protocolCode == 401 || error.protocolCode == 403 || error.reason == .Unauthorized || error.reason == .Forbidden {
      event["authFailed"] = true
    }
    emit(event)
  }

  private func emitRegistration() {
    guard let account = core.defaultAccount else { return }
    emit(["type": "registration", "state": registrationString(account.state), "message": "", "push": pushStatus()])
  }

  /// Whether a closed / locked app can ring, shown on the home screen.
  /// - "off": push relay disabled (rings only while the app is open)
  /// - "noToken": iOS has not given a VoIP push token yet
  /// - "pending": token present, waiting for the REGISTER that carries it
  /// - "ready": registered through the relay with pn-prid / pn-provider / pn-param
  func pushStatus() -> String {
    guard let account = core.defaultAccount, let params = account.params else { return "none" }
    if !params.pushNotificationAllowed { return "off" }
    if account.state == .Ok, let contact = account.contactAddress,
       contact.hasUriParam(uriParamName: "pn-prid"),
       !contact.getUriParam(uriParamName: "pn-prid").isEmpty {
      return "ready"
    }
    if (params.pushNotificationConfig?.voipToken ?? "").isEmpty { return "noToken" }
    return "pending"
  }

  private func registrationString(_ s: RegistrationState) -> String {
    switch s {
    case .Ok: return "ok"
    case .Progress: return "progress"
    case .Failed: return "failed"
    case .Cleared: return "cleared"
    case .Refreshing: return "progress"
    default: return "none"
    }
  }

  // MARK: - Call history

  /// Call history for the history tab, newest first.
  /// Linphone keeps it in its own database in the app container.
  func callLogs(limit: Int = 300) -> [[String: Any]] {
    let logs = core.callLogs.sorted { $0.startDate > $1.startDate }
    // Outgoing calls usually carry no display name: reuse the name seen
    // on another call with the same extension.
    var names: [String: String] = [:]
    for log in logs {
      if let a = log.remoteAddress, let user = a.username, let name = a.displayName, !name.isEmpty,
         names[user] == nil {
        names[user] = name
      }
    }
    return logs.prefix(limit).map { log in
      let a = log.remoteAddress
      let user = a?.username ?? ""
      let name = (a?.displayName).flatMap { $0.isEmpty ? nil : $0 } ?? names[user] ?? ""
      return [
        "id": log.callId ?? "",
        "direction": log.dir == .Outgoing ? "outgoing" : "incoming",
        "status": PhoneManager.callLogStatus(log),
        "remote": user,
        "remoteName": name,
        "remoteUri": a?.asStringUriOnly() ?? "",
        "startMs": Int(log.startDate) * 1000,
        "duration": log.duration,
      ]
    }
  }

  private static func callLogStatus(_ log: CallLog) -> String {
    switch log.status {
    case .Success: return "answered"
    case .Missed: return "missed"
    // An incoming call the caller gave up on before we answered is a missed call.
    case .Aborted, .EarlyAborted: return log.dir == .Incoming ? "missed" : "canceled"
    case .Declined: return "declined"
    case .AcceptedElsewhere: return "answeredElsewhere"
    case .DeclinedElsewhere: return "declined"
    }
  }

  var missedCallsCount: Int { core.missedCallsCount }

  func resetMissedCalls() {
    core.resetMissedCallsCount()
    emitCallLogsChanged()
  }

  func deleteCallLog(id: String) {
    guard !id.isEmpty, let log = core.findCallLogFromCallId(callId: id) else { return }
    core.removeCallLog(callLog: log)
    emitCallLogsChanged()
  }

  func clearCallLogs() {
    core.clearCallLogs()
    core.resetMissedCallsCount()
    emitCallLogsChanged()
  }

  private func emitCallLogsChanged() {
    emit(["type": "callLogs", "missed": core.missedCallsCount])
  }

  // MARK: - Calls

  func call(_ number: String) throws {
    guard currentCall == nil else { throw err("通話中です") }
    guard let account = core.defaultAccount,
          let domain = account.params?.identityAddress?.domain else { throw err("アカウントが未設定です") }
    let target = number.contains("@") ? number : "\(number)@\(domain)"
    guard let address = core.interpretUrl(url: "sip:\(target)", applyInternationalPrefix: false) else {
      throw err("宛先が正しくありません")
    }
    callKit.startOutgoing(address: address, handle: number)
  }

  func hangUp() { callKit.requestEnd() }
  func answer() { callKit.requestAnswer() }
  func setMuted(_ muted: Bool) { callKit.requestMute(muted) }
  func setHeld(_ held: Bool) { callKit.requestHold(held) }

  func setSpeaker(_ on: Bool) {
    speakerOn = on
    let wanted: AudioDevice.Kind = on ? .Speaker : .Microphone
    if let device = core.audioDevices.first(where: { $0.type == wanted && $0.hasCapability(capability: .CapabilityPlay) })
      ?? core.audioDevices.first(where: { $0.type == (on ? .Speaker : .Earpiece) }) {
      currentCall?.outputAudioDevice = device
    }
    emitCall()
  }

  func sendDtmf(_ digit: String) {
    guard let c = digit.utf8.first else { return }
    try? currentCall?.sendDtmf(dtmf: CChar(c))
  }

  private func onCallStateChanged(call: Call, state: Call.State, message: String) {
    NSLog("[ValidPhone] call \(state): \(message)")
    switch state {
    case .PushIncomingReceived:
      // App woken by push: the INVITE has not arrived yet.
      // Every VoIP push must be reported to CallKit. If it is not, iOS
      // kills the app and, after repeated misses, stops delivering VoIP
      // pushes to it altogether (closed app no longer rings).
      if let previous = currentCall, previous !== call, PhoneManager.isFinished(previous) {
        // A call that ended without us seeing its end state: do not let it
        // block the new one.
        NSLog("[ValidPhone] clearing stale call (\(previous.state))")
        callKit.reportEnded(remote: true)
        currentCall = nil
      }
      if currentCall == nil {
        currentCall = call
        callKit.reportIncoming(handle: "ValidPhone", displayName: nil)
      } else if currentCall !== call {
        // Busy: show it to CallKit and end it at once, then decline.
        callKit.reportIncomingAndEnd()
        try? call.decline(reason: .Busy)
        return
      }
    case .IncomingReceived:
      if currentCall == nil || currentCall === call || callKit.waitingForInvite {
        currentCall = call
        let handle = call.remoteAddress?.username ?? call.remoteAddress?.asStringUriOnly() ?? ""
        let name = call.remoteAddress?.displayName
        if callKit.currentUUID == nil {
          callKit.reportIncoming(handle: handle, displayName: name)
        } else {
          callKit.updateIncoming(handle: handle, displayName: name)
        }
      } else {
        // MVP: a second call while busy is declined.
        try? call.decline(reason: .Busy)
        return
      }
    case .OutgoingRinging:
      callKit.reportOutgoingStarted()
    case .Connected:
      callKit.reportConnected(outgoing: call.dir == .Outgoing)
    case .End, .Error, .Released:
      if call === currentCall || currentCall == nil {
        callKit.reportEnded(remote: state != .Error)
        currentCall = nil
        speakerOn = false
      }
    default:
      break
    }
    if call === currentCall || state == .Released || state == .End {
      emitCall(call: call, state: state, message: message)
    }
  }

  static func isFinished(_ call: Call) -> Bool {
    call.state == .End || call.state == .Released || call.state == .Error
  }

  func callInfo() -> [String: Any] {
    guard let call = currentCall else { return ["type": "call", "state": "idle"] }
    return callEvent(call: call, state: call.state, message: "")
  }

  private func emitCall(call: Call? = nil, state: Call.State? = nil, message: String = "") {
    guard let c = call ?? currentCall else { emit(["type": "call", "state": "idle"]); return }
    emit(callEvent(call: c, state: state ?? c.state, message: message))
  }

  private func callEvent(call: Call, state: Call.State, message: String) -> [String: Any] {
    let s: String
    switch state {
    case .IncomingReceived, .PushIncomingReceived, .IncomingEarlyMedia: s = "incoming"
    case .OutgoingInit, .OutgoingProgress, .OutgoingRinging, .OutgoingEarlyMedia: s = "outgoing"
    case .Connected, .StreamsRunning, .Updating, .UpdatedByRemote, .Resuming: s = "active"
    case .Paused, .Pausing: s = "held"
    case .PausedByRemote: s = "heldByRemote"
    case .End, .Released, .Error: s = "ended"
    default: s = "active"
    }
    return [
      "type": "call",
      "state": s,
      "remote": call.remoteAddress?.username ?? "",
      "remoteName": call.remoteAddress?.displayName ?? "",
      "direction": call.dir == .Outgoing ? "outgoing" : "incoming",
      "muted": !core.micEnabled,
      "speaker": speakerOn,
      "duration": call.duration,
      "message": message,
    ]
  }

  func emit(_ event: [String: Any]) {
    DispatchQueue.main.async { self.eventSink?(event) }
  }

  private func err(_ m: String) -> NSError {
    NSError(domain: "ValidPhone", code: 2, userInfo: [NSLocalizedDescriptionKey: m])
  }
}
