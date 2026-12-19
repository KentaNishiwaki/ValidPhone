# ValidPhone

Valid Code 株式会社の SIP ソフトフォンアプリ(iOS / Android)。

- 任意の PBX(FreePBX / Asterisk / クラウドPBX など)の内線として登録
- 「アプリを閉じていても着信する」をオンにすると、Valid Code のプッシュ中継サーバー
  (Flexisip、既定は「SIPサーバー:5070」、例 `pbx.validcode.jp:5070`、変更可)経由で登録し、プッシュ(iOS: VoIP プッシュ + CallKit、Android: FCM + 全画面の着信通知)で着信
- 画面は Flutter、通話処理は iOS が Swift(Linphone SDK 5.5.36 / CallKit / PushKit)、Android が Kotlin(Linphone SDK 5.5 系の最新 / FCM)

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
android/app/src/main/kotlin/jp/validcode/validphone/
  ValidPhoneApplication.kt  起動時に PhoneManager を開始(プッシュで起こされたときも画面より先)
  MainActivity.kt           Flutter 画面、権限の確認、ロック画面上の表示
  phone/PhoneManager.kt     Linphone Core、アカウント、発着信(iOS 版と同じ動き)
  phone/CallNotifications.kt 着信・通話中の通知(CallKit の代わり)と通話用フォアグラウンドサービス
  phone/PhoneBridge.kt      MethodChannel / EventChannel(iOS と同じ API)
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

## ビルド(Android)

必要: Android Studio(Android SDK・JDK 17 以降)、Flutter 3.50 以降。`flutter doctor` で Android の項目が OK になっていること。

```sh
flutter pub get
flutter run            # Android 端末を USB 接続(開発者向けオプションで USB デバッグをオン)
```

- パッケージ名(applicationId): `jp.validcode.validphone`(変更しない)
- 最小 Android: 9(API 28)
- Linphone SDK は `https://download.linphone.org/maven_repository` から Gradle が取得(初回は時間がかかります)
- FCM: Firebase コンソールで Android アプリ `jp.validcode.validphone` を登録し、`google-services.json` を
  `android/app/google-services.json` に置く(コミットしない)。無い場合もビルド・通話はできるが、閉じた状態の着信は不可
  (ホーム画面に「プッシュ未取得」と表示)
- Google Play 用の署名: `android/key.properties`(`storeFile` / `storePassword` / `keyAlias` / `keyPassword`)と
  アップロード鍵(.jks)を用意すると `flutter build appbundle` がその鍵で署名する。どちらもコミットしない
- 着信は全画面通知で表示(ロック中も)。Android 14 以降は「全画面通知」の許可が必要で、Google Play 配布では
  Play Console の申告(通話アプリ)で許可される

## 閉じたアプリへの着信(プッシュ)

- アカウント設定で「アプリを閉じていても着信する」をオン → プッシュ中継サーバー(既定は SIPサーバーのホスト名 + `:5070`、Flexisip)へ TCP で登録し、
  Contact に `pn-provider` / `pn-prid` / `pn-param` が付く(Linphone SDK が PushKit / FCM のトークンから自動生成。Android は `pn-provider=fcm`)。
- ホーム画面の2行目に状態を表示: 「準備OK」= プッシュ情報付きで登録済み。「プッシュ未取得」= iOS から VoIP トークンが来ていない。
- iOS はアプリが画面から消えると数秒で SIP 接続を止める。これは正常で、着信は VoIP プッシュ → CallKit で受ける。
  アプリに戻ると即座に再登録する。
- Android はアプリを閉じてもしばらく SIP 接続が残るが、いずれ OS が止める。着信は FCM プッシュ → 全画面の着信通知で受ける。
- Flexisip で Android へプッシュするには、Firebase のサービスアカウント鍵(JSON)をサーバーに置き、
  `flexisip.conf` の `[module::PushNotification]` に `firebase-service-accounts=<Firebase のプロジェクト番号(送信者ID。アプリが pn-param に入れる値)>:<鍵のパス>` を設定する(鍵はコミットしない)。
- 現状の Flexisip(pbx.validcode.jp)は同じ VPS の FreePBX にしか転送しない。他社 PBX 対応は今後。
- PBX(FreePBX/Asterisk)側: プッシュ利用の内線は **Qualify Frequency = 0**(OPTIONS による死活監視をしない)。
  Asterisk は到達不能(Unavailable)と判定した Contact には発信しないため、アプリを閉じると着信しなくなる。

### テスト手順

1. `flutter run --release` で端末にインストールし、設定でプッシュ中継をオン → 保存して接続
2. ホーム画面が「接続済み」「閉じていても着信: 準備OK」になるのを確認
3. アプリを上スワイプで終了(または画面ロック)し、1分以上待つ
4. 別の内線から発信 → ロック画面/CallKit で着信し、応答して通話できること

## 秘密情報

証明書(.p12 / .pem / .p8)、プロビジョニングプロファイル、パスワード、`google-services.json`、Android の署名鍵(.jks / key.properties)、Firebase のサービスアカウント鍵はコミットしない(`.gitignore` 済み)。

## ライセンス

ValidPhone は **GNU Affero General Public License v3.0 以降(AGPL-3.0-or-later)** で公開しています。
Copyright (C) 2026 Valid Code Co., Ltd.

- 全文: [LICENSE](LICENSE)
- 著作権表示・ソースの入手先・同梱ライブラリ一覧: [NOTICE.md](NOTICE.md)
- 各ソースファイルの先頭に著作権とライセンスの表示(SPDX: `AGPL-3.0-or-later`)
- アプリ内: アカウント画面の「Open Source Licenses」と「All licenses」
- Linphone SDK(Belledonne Communications)は AGPL-3.0 で改変せずに利用

### 公開時に守ること

- App Store / Google Play に出すバージョンと同じソースをこのリポジトリで公開し、タグ(例 `v1.0.0`)を付ける
- Linphone SDK を改造したら、その改造も公開する
- 利用者の AGPL 上の権利(コピー・改造・再配布)を制限する規約を付けない
- 同梱ライブラリを追加・変更したら `NOTICE.md` と `lib/licenses.dart` を更新する
