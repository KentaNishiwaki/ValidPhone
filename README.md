# ValidPhone

Valid Code 株式会社の SIP ソフトフォンアプリ(iOS 先行、Android は後日)。

- 任意の PBX(FreePBX / Asterisk / クラウドPBX など)の内線として登録
- 「アプリを閉じていても着信する」をオンにすると、Valid Code のプッシュ中継サーバー
  (Flexisip、既定は「SIPサーバー:5070」、例 `pbx.validcode.jp:5070`、変更可)経由で登録し、VoIP プッシュ + CallKit で着信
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

## 閉じたアプリへの着信(プッシュ)

- アカウント設定で「アプリを閉じていても着信する」をオン → プッシュ中継サーバー(既定は SIPサーバーのホスト名 + `:5070`、Flexisip)へ TCP で登録し、
  Contact に `pn-provider` / `pn-prid` / `pn-param` が付く(Linphone SDK が PushKit トークンから自動生成)。
- ホーム画面の2行目に状態を表示: 「準備OK」= プッシュ情報付きで登録済み。「プッシュ未取得」= iOS から VoIP トークンが来ていない。
- iOS はアプリが画面から消えると数秒で SIP 接続を止める。これは正常で、着信は VoIP プッシュ → CallKit で受ける。
  アプリに戻ると即座に再登録する。
- 現状の Flexisip(pbx.validcode.jp)は同じ VPS の FreePBX にしか転送しない。他社 PBX 対応は今後。
- PBX(FreePBX/Asterisk)側: プッシュ利用の内線は **Qualify Frequency = 0**(OPTIONS による死活監視をしない)。
  Asterisk は到達不能(Unavailable)と判定した Contact には発信しないため、アプリを閉じると着信しなくなる。

### テスト手順

1. `flutter run --release` で端末にインストールし、設定でプッシュ中継をオン → 保存して接続
2. ホーム画面が「接続済み」「閉じていても着信: 準備OK」になるのを確認
3. アプリを上スワイプで終了(または画面ロック)し、1分以上待つ
4. 別の内線から発信 → ロック画面/CallKit で着信し、応答して通話できること

## 秘密情報

証明書(.p12 / .pem / .p8)、プロビジョニングプロファイル、パスワードはコミットしない(`.gitignore` 済み)。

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
