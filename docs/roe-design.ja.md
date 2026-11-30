# 選択可能な検査許可範囲（RoE）

状態: 必須機能だが未実装。指定された兄弟checkoutには認可範囲機構を削除した記述がある。選べる検査範囲を新しい安全機能として実装する。固定ブラウザ版は既存ワークフローの基準として維持する。

## 画面・操作

- 対象へ通信する検査の前に、名前付きRoEプロファイルを選ぶ。未選択タスクはローカル分析に使えるが、外部対象の名前解決・接続はできない。
- タスク送信前に、正確な版、対象/除外、protocol/port、許可検査種別、通信上限、追加承認条件を表示する。
- プロファイルIDと版は変更不能。編集は新版を作り、実行中タスクは選択時のsnapshotを保持する。対象や権限を広げる場合は変更前後の差分を示し、そのタスクへの適用確認を求める。
- 会社/資産カタログは入力補助に使えるが、登録されていることは許可を意味しない。タスクにリテラルな規則を保存し、後日のカタログ変更で範囲を広げない。
- RoE選択だけで破壊的操作、認証情報、データ変更、高影響操作を許可しない。許可書、認証情報、個人情報は既定で収集しない。

## プロファイルとsnapshot

各版は安定したID、名前、単調増加する版番号、canonical digest、1件以上の正のルール（完全一致host、明示選択したサブドメイン、IP/CIDR）、常に優先する除外、許可protocol/port、対応する検査種別、要求/並列/時間上限、追加承認条件を持つ。正の対象なし、wildcard/glob、不正/曖昧な対象、未対応protocol、platform上限を超える値は拒否する。

各実行にserver検証済みの版と変更不能snapshot digestを保存する。欠落、削除済み、古い、不一致、検証不能なら対象通信を拒否する。過去版は監査のため読取可能にし、上書きしない。

## 強制境界

選択画面だけではセキュリティ境界にならない。同じsnapshotを次で強制する。
1. ネイティブの作成/開始時に範囲未選択の誤操作を防ぐ。
2. ゲストのtask管理とtool認可でcontext欠落・古さを判定し、対象toolを拒否する。
3. 最後のゲストegressで、接続/packet送出直前にhostルール、名前解決後IP、port、protocolを照合する。接続先をpinし、redirect、後続DNS、IPv4/IPv6、VPN経路変更で再検査する。
4. ゲストOS通信制御で直接通信、raw socket、別DNS、UDP、VPN、subprocess迂回を防ぎ、必ず対象対応gatewayを通す。クラウドproviderと通常のWeb閲覧は別ポリシーにする。

現在のゲストはネットワークデバイスなしで起動する。隔離ゲストで対象対応境界を実証するまで無効のままにする。開発中も未対応の対象通信は拒否する。private/loopback/link-local/multicast/予約済み宛先は、隔離されたprivate-network検査を実装するまで拒否する。

## APIと導入計画

固定backendにはRoE APIがないため、認証付きの管理拡張とDB migrationを追加する。
- GET /api/roe/profiles はprofile ID/版を返す。
- POST /api/roe/profiles は検証済み初版を作る。
- POST /api/roe/profiles/{id}/versions は変更不能な新版を作る。
- GET /api/roe/profiles/{id}/versions/{version} は確認用の版を返す。
- task作成時にprofile ID/版を受け取り、server検証済みsnapshotを原子的に保存する。client作成snapshotを許可根拠にしない。

T21a — Go検証/DB/API試験を先に作る。host/IP/CIDR正規化、除外、版管理、上限、不正入力、古いID、migration、snapshot原子性を隔離PostgreSQL fixtureで確認。
T21b — 日英のRoE管理画面とタスク作成での選択を追加する。範囲要約を表示し、編集は新版、拡張時は差分/確認を必須にする。ローカル専用タスクは使えるが、有効なprofileなしでは対象操作を止める。キーボードとVoiceOverも確認する。
T21c — server検証済みsnapshotに各実行を固定する。snapshotのない旧taskは対象通信不可。取消、古いtask/session/runtime、再起動、履歴を試験する。
T21d — ゲスト管理とすべての対象tool入口でsnapshotを強制する。承認dialogから除外や任意hostを追加できない。範囲拡張は新版と明示確認を必要とする。
T21e — 全対応protocolを最終egress境界で強制できるまでゲストNICを無効にする。合成ローカル対象だけで境界での許可/拒否を証明し、DNS rebinding、redirect、A/AAAA、IPv6、private/予約範囲、誤port/protocol、VPN変更、直接socket、subprocess迂回を試す。公開対象には通信しない。

画面/API/unit testだけで完了にしない。最終受入には署名済みアプリ、使い捨てゲスト、実通信境界での許可/拒否、再起動後の保存、日英、キーボード/VoiceOver、差分レビューを必要とする。兄弟版target gateは個別通信先の承認方法を参考にするが、変更不能RoEやegress強制の代替にしない。

## UI調査

Lazywebのdesktop検索は弱く、ポリシー設定に使える画面ではなく製品紹介が中心だった。レイアウトは流用せず、既存ネイティブのタスク/設定画面に合わせる。固定ブラウザ版は収録済みワークフローだけを比較基準にする。
