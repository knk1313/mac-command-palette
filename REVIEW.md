# REVIEW.md

このファイルは、このリポジトリのコードをレビューするAI（Claude Codeの`/code-review`、repo-kitの診断のスキルなど）と人間のレビュアーに、**何を問題とみなすか**を伝える。短く保ち、同じ指摘が繰り返し出たら決まりとして書き足す。

## 問題とみなすもの

- ウィンドウが、メニューバーやDockに重なる位置、または画面の外に置かれる
- マルチディスプレイの配置（上下・左右、解像度違い）で、ウィンドウが別の画面に飛ぶ、またはずれる
- Cocoa座標とAX座標の変換を、`WindowSnapCore/CoordinateConverter.swift`の外に書く
- 操作できないウィンドウ（フルスクリーン、最小化中、固定サイズ）や応答しないアプリで、クラッシュする、またはメインスレッドが止まる
- アクセシビリティの許可がないときにクラッシュする、または許可した後に再起動が要る
- ホットキーの二重登録や解除漏れ。設定画面でキーを入力している間に、ホットキーが動く
- 操作をコマンドの登録（`CommandRegistry`）を通さずに、ホットキーやメニューへ直接つなぐ
- 保存した設定（ショートカット、余白など）が、更新の後に読めなくなる、または消える
- 純粋関数（`WindowSnapCore/`）を変えたのに、テストを足していない
- READMEが、実装と違うショートカットや手順を書いている

## 重く見る場所

壊れたときの痛みが大きく、人間が必ず読む場所。

- `WindowSnapCore/CoordinateConverter.swift`、`WindowSnapCore/ScreenResolver.swift`（座標系と画面の判定）
- `WindowSnap/Accessibility/`（AX APIの呼び出し）
- `WindowSnap/HotKeys/HotKeyCenter.swift`（CarbonのC関数とポインタ）
- `WindowSnap/Settings/AppSettings.swift`、`WindowSnapCore/KeyBindingCoding.swift`（保存の形式）
- `WindowSnap.xcodeproj/project.pbxproj`（署名、`LSUIElement`、サンドボックスの設定）
- `.github/workflows/`

## 見なくてよいパス

- `build/`、`DerivedData/`（ビルドの生成物）
- `xcuserdata/`（個人の設定）

## 指摘の出し方

- 最初の1行に、件数の要約を書く。問題がなければ「問題なし」とはっきり書く
- 指摘には、必ず`ファイル:行`を付ける。ファイル名を推測で書かない
- 重要度の順に並べ、「重要」「細かい」「既存」に分ける。「既存」は、この変更より前からある問題で、変更の作者に直させない
- 書き方の好みや、lint・formatterで済む指摘は出さない
- 同じ種類の問題は1件にまとめ、該当する箇所をすべて挙げる
- 前のレビューで指摘し、作者が理由を添えて閉じたものは、繰り返さない
- 3回レビューしても指摘が尽きないときは、細かな直しを重ねるのをやめ、作り方そのものを見直すよう作者に伝える
