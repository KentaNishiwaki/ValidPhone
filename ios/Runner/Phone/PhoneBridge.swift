//
//  PhoneBridge.swift
//  ValidPhone
//
//  Method/Event channels between Flutter (UI) and PhoneManager (native).
//

import Flutter
import Foundation

final class PhoneBridge: NSObject, FlutterStreamHandler {
  static let methodChannelName = "jp.validcode.validphone/phone"
  static let eventChannelName = "jp.validcode.validphone/phone_events"

  private var methodChannel: FlutterMethodChannel?
  private var eventChannel: FlutterEventChannel?

  func attach(messenger: FlutterBinaryMessenger) {
    let methods = FlutterMethodChannel(name: PhoneBridge.methodChannelName, binaryMessenger: messenger)
    methods.setMethodCallHandler { [weak self] call, result in self?.handle(call, result: result) }
    methodChannel = methods

    let events = FlutterEventChannel(name: PhoneBridge.eventChannelName, binaryMessenger: messenger)
    events.setStreamHandler(self)
    eventChannel = events
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let phone = PhoneManager.shared
    let args = call.arguments as? [String: Any] ?? [:]
    do {
      switch call.method {
      case "getAccount":
        result(phone.accountInfo())
      case "saveAccount":
        try phone.saveAccount(AccountSettings(dict: args))
        result(nil)
      case "updatePassword":
        phone.updatePassword(args["password"] as? String ?? "")
        result(nil)
      case "removeAccount":
        phone.removeAccount()
        result(nil)
      case "getCall":
        result(phone.callInfo())
      case "call":
        try phone.call(args["number"] as? String ?? "")
        result(nil)
      case "hangUp":
        phone.hangUp(); result(nil)
      case "answer":
        phone.answer(); result(nil)
      case "setMuted":
        phone.setMuted(args["muted"] as? Bool ?? false); result(nil)
      case "setHeld":
        phone.setHeld(args["held"] as? Bool ?? false); result(nil)
      case "setSpeaker":
        phone.setSpeaker(args["on"] as? Bool ?? false); result(nil)
      case "sendDtmf":
        phone.sendDtmf(args["digit"] as? String ?? ""); result(nil)
      case "getCallLogs":
        result(["logs": phone.callLogs(), "missed": phone.missedCallsCount])
      case "deleteCallLog":
        phone.deleteCallLog(id: args["id"] as? String ?? ""); result(nil)
      case "clearCallLogs":
        phone.clearCallLogs(); result(nil)
      case "resetMissedCalls":
        phone.resetMissedCalls(); result(nil)
      case "getVersion":
        let info = Bundle.main.infoDictionary
        let app = "\(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
        result(["sdk": linphoneVersion, "apns": PhoneManager.apnsProvider, "app": app])
      default:
        result(FlutterMethodNotImplemented)
      }
    } catch {
      result(FlutterError(code: "error", message: error.localizedDescription, details: nil))
    }
  }

  private var linphoneVersion: String { PhoneManager.sdkVersion }

  // MARK: FlutterStreamHandler

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    PhoneManager.shared.eventSink = { events($0) }
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    PhoneManager.shared.eventSink = nil
    return nil
  }
}
