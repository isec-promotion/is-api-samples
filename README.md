# ISAPI Camera Verification Samples

ISAPI 対応カメラ向けの動作検証用リポジトリです。  
検証用のサンプルコードを配置し、接続確認や API 呼び出し例をまとめてお客さまへ共有することを目的としています。

## Purpose

- ISAPI API の接続確認
- 認証付きリクエストのサンプル共有
- 実機検証時のレスポンス確認
- お客さま向けの説明資料・サンプルコードの整理
- 前機種と後継機で PTZ 操作・画質変更 API に差異があるかの確認

## Assumed Use Cases

- カメラ情報の取得
- PTZ 操作の確認
- スナップショット取得
- イベント・アラーム関連 API の疎通確認
- 設定値取得 API の確認

## Repository Policy

- このリポジトリには、顧客説明用の最小限で分かりやすいサンプルコードを配置します
- 接続先情報や認証情報はソースコードへ直接書かず、`.env` で管理します
- 実機固有の値や機密情報はコミットしません

## Expected Structure

```text
.
├─ README.md
├─ .env.example
├─ .gitignore
├─ samples/
│  ├─ get-device-info.*
│  ├─ get-ptz-status.*
│  └─ move-ptz.*
└─ docs/
   └─ api-notes.md
```

## Environment Variables

`.env.example` をコピーして `.env` を作成し、検証対象カメラの接続情報を設定してください。

```bash
cp .env.example .env
```

PowerShell の場合:

```powershell
Copy-Item .env.example .env
```

前機種・後継機の2台を比較する場合は、`.env.sample` の `CAMERA_PREVIOUS_*` と `CAMERA_SUCCESSOR_*` を `.env` に設定してください。

## Basic Configuration Items

- `CAMERA_HOST`: カメラの IP アドレスまたはホスト名
- `CAMERA_PORT`: 接続ポート
- `CAMERA_PROTOCOL`: `http` または `https`
- `CAMERA_USERNAME`: 認証ユーザー名
- `CAMERA_PASSWORD`: 認証パスワード
- `REQUEST_TIMEOUT_MS`: リクエストタイムアウト

## Notes

- 実機によって利用できる API やレスポンス形式が異なる場合があります
- 自己署名証明書を利用する環境では HTTPS 接続時の証明書エラーに注意してください
- 顧客提示前に、認証情報や実環境の IP アドレスが含まれていないことを確認してください
