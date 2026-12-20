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
//  CallKitManager.swift
//  ValidPhone
//
//  Bridges Linphone calls to CallKit (system call UI, lock screen,
//  audio session). Based on Linphone's verified 4-CallKitTutorial.
//

import Foundation
import CallKit
import AVFoundation
import linphonesw

final class CallKitManager: NSObject {
  weak var manager: PhoneManager?

  private let provider: CXProvider
  private let controller = CXCallController()

  /// UUID of the call currently known to CallKit.
  private(set) var currentUUID: UUID?
  /// True while CallKit was told about a pushed call whose INVITE has not arrived yet.
  private(set) var waitingForInvite = false
  /// Outgoing call address waiting for CXStartCallAction.
  private var pendingOutgoing: Address?

  override init() {
    let config = CXProviderConfiguration()
    config.supportsVideo = false
    config.supportedHandleTypes = [.generic, .phoneNumber]
    config.maximumCallsPerCallGroup = 1
    config.maximumCallGroups = 1
    config.includesCallsInRecents = true
    provider = CXProvider(configuration: config)
    super.init()
    provider.setDelegate(self, queue: nil)
  }

  private var core: Core? { manager?.core }

  // MARK: - Incoming

  func reportIncoming(handle: String, displayName: String?) {
    let uuid = UUID()
    currentUUID = uuid
    waitingForInvite = (handle == "ValidPhone")
    let update = CXCallUpdate()
    update.remoteHandle = CXHandle(type: .generic, value: handle)
    update.localizedCallerName = (displayName?.isEmpty == false) ? displayName : handle
    update.hasVideo = false
    update.supportsHolding = true
    update.supportsDTMF = true
    // Must be reported immediately when woken by a VoIP push, or iOS kills the app.
    provider.reportNewIncomingCall(with: uuid, update: update) { error in
      if let error = error { NSLog("[ValidPhone] reportNewIncomingCall error: \(error)") }
    }
  }

  /// For a VoIP push that cannot be taken (already in a call): iOS still
  /// requires it to be reported, so report it and end it right away.
  func reportIncomingAndEnd() {
    let uuid = UUID()
    let update = CXCallUpdate()
    update.remoteHandle = CXHandle(type: .generic, value: "ValidPhone")
    update.hasVideo = false
    provider.reportNewIncomingCall(with: uuid, update: update) { [provider] error in
      if let error = error { NSLog("[ValidPhone] busy push report error: \(error)") }
      provider.reportCall(with: uuid, endedAt: nil, reason: .unanswered)
    }
  }

  /// Replace the placeholder caller shown at push time with the real caller.
  func updateIncoming(handle: String, displayName: String?) {
    guard let uuid = currentUUID else { return }
    waitingForInvite = false
    let update = CXCallUpdate()
    update.remoteHandle = CXHandle(type: .generic, value: handle)
    update.localizedCallerName = (displayName?.isEmpty == false) ? displayName : handle
    provider.reportCall(with: uuid, updated: update)
  }

  // MARK: - Outgoing

  func startOutgoing(address: Address, handle: String) {
    let uuid = UUID()
    currentUUID = uuid
    pendingOutgoing = address
    let action = CXStartCallAction(call: uuid, handle: CXHandle(type: .generic, value: handle))
    controller.request(CXTransaction(action: action)) { error in
      if let error = error {
        NSLog("[ValidPhone] start call error: \(error)")
        self.currentUUID = nil
        self.pendingOutgoing = nil
        self.manager?.emit(["type": "call", "state": "ended", "message": error.localizedDescription])
      }
    }
  }

  func reportOutgoingStarted() {
    guard let uuid = currentUUID else { return }
    provider.reportOutgoingCall(with: uuid, startedConnectingAt: nil)
  }

  func reportConnected(outgoing: Bool) {
    guard let uuid = currentUUID, outgoing else { return }
    provider.reportOutgoingCall(with: uuid, connectedAt: nil)
  }

  // MARK: - Requests from the app UI

  func requestEnd() {
    guard let uuid = currentUUID else {
      try? manager?.currentCall?.terminate()
      return
    }
    request(CXEndCallAction(call: uuid))
  }

  func requestAnswer() {
    guard let uuid = currentUUID else { return }
    request(CXAnswerCallAction(call: uuid))
  }

  func requestMute(_ muted: Bool) {
    guard let uuid = currentUUID else { return }
    request(CXSetMutedCallAction(call: uuid, muted: muted))
  }

  func requestHold(_ held: Bool) {
    guard let uuid = currentUUID else { return }
    request(CXSetHeldCallAction(call: uuid, onHold: held))
  }

  private func request(_ action: CXAction) {
    controller.request(CXTransaction(action: action)) { error in
      if let error = error { NSLog("[ValidPhone] CallKit request error: \(error)") }
    }
  }

  // MARK: - Ended (by remote or error)

  func reportEnded(remote: Bool) {
    guard let uuid = currentUUID else { return }
    provider.reportCall(with: uuid, endedAt: nil, reason: remote ? .remoteEnded : .failed)
    currentUUID = nil
    waitingForInvite = false
    pendingOutgoing = nil
  }
}

extension CallKitManager: CXProviderDelegate {
  func providerDidReset(_ provider: CXProvider) {
    try? core?.terminateAllCalls()
    currentUUID = nil
    waitingForInvite = false
  }

  func provider(_ provider: CXProvider, perform action: CXStartCallAction) {
    guard let core = core, let address = pendingOutgoing else { action.fail(); return }
    pendingOutgoing = nil
    // The audio session must be configured before the call starts.
    core.configureAudioSession()
    if let call = core.inviteAddress(addr: address) {
      manager?.currentCall = call
      action.fulfill()
    } else {
      currentUUID = nil
      action.fail()
      manager?.emit(["type": "call", "state": "ended", "message": "発信できませんでした"])
    }
  }

  func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
    guard let core = core else { action.fail(); return }
    // Audio session may only be configured here while in background.
    core.configureAudioSession()
    // Same as the verified tutorial: accepting a pushed call before its
    // INVITE arrives is handled by Linphone (it answers once it arrives).
    do { try manager?.currentCall?.accept() } catch { NSLog("[ValidPhone] accept error: \(error)") }
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
    if let call = manager?.currentCall, call.state != .End, call.state != .Released {
      if call.dir == .Incoming && (call.state == .IncomingReceived || call.state == .PushIncomingReceived) {
        try? call.decline(reason: .Declined)
      } else {
        try? call.terminate()
      }
    }
    currentUUID = nil
    waitingForInvite = false
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXSetMutedCallAction) {
    core?.micEnabled = !action.isMuted
    manager?.emit(manager?.callInfo() ?? [:])
    action.fulfill()
  }

  func provider(_ provider: CXProvider, perform action: CXSetHeldCallAction) {
    guard let call = manager?.currentCall else { action.fail(); return }
    do {
      if action.isOnHold { try call.pause() } else { try call.resume() }
      action.fulfill()
    } catch {
      action.fail()
    }
  }

  func provider(_ provider: CXProvider, perform action: CXPlayDTMFCallAction) {
    manager?.sendDtmf(action.digits)
    action.fulfill()
  }

  func provider(_ provider: CXProvider, timedOutPerforming action: CXAction) {}

  func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
    core?.activateAudioSession(activated: true)
  }

  func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
    core?.activateAudioSession(activated: false)
  }
}
