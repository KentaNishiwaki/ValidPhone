# ValidPhone

Valid Code 株式会社の SIP ソフトフォンアプリ(iOS 先行、Android は後日)。

- 任意の PBX(FreePBX / Asterisk / クラウドPBX など)の内線として登録
- 「アプリを閉じていても着信する」をオンにすると、Valid Code のプッシュ中継サーバー
  (Flexisip、既定 `pbx.validcode.jp:5070`)経由で登録し、VoIP プッシュ + CallKit で着信
- 画面は Flutter、通話処理は Swift(Linphone SDK 5.5.36 / CallKit / PushKit)

## 構成

```
lib/                      Flutter(画面)
  main.dart               画面の切り替え(設定 / ダイヤル / 通話)
  phone/phone_service.dart  ネイティブとのチャネル
  screens/                アカウント設定・ダイヤル・通話画面
ios/Runner/
  AppDelegate.swift       起動時に PhoneManager を開始(Flutter より先)
  Phone/PhoneManager.swift   Linphone Core、アカウント、発着信
  Phone/CallKitManager.swift CallKit 連携
  Phone/PhoneBridge.swift    MethodChannel / EventChannel
```

チャネル名: `jp.validcode.validphone/phone`(メソッド)、`jp.validcode.validphone/phone_events`(イベント)

## ビルド(Mac)

必要: Xcode 26 以降、Flutter 3.50 以降(Swift Package Manager 対応)

```sh
git clone https://github.com/KentaNishiwaki/ValidPhone.git
cd ValidPhone
flutter pub get
flutter run            # iPhone を USB 接続した状態で
```

Xcode で開く場合は `ios/Runner.xcworkspace`。初回は Linphone SDK(約数百MB)のダウンロードに時間がかかります。

- Bundle ID: `jp.validcode.validphone`(変更しない)
- Team: VALID CODE CO., LTD(`K3R6HUBW68`)
- 最小 iOS: 15.0(iPad Air 2 / iOS 15.8 で確認するため)
- APNs: 開発署名のビルドは `apns.dev`、App Store / TestFlight は `apns` を自動選択

## 秘密情報

証明書(.p12 / .pem / .p8)、プロビジョニングプロファイル、パスワードはコミットしない(`.gitignore` 済み)。

## ライセンス

Linphone SDK は AGPLv3(または Belledonne Communications の商用ライセンス)。App Store 配布前にライセンス形態を決定すること。
