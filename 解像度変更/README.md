# 解像度変更サンプル

ISAPI 対応カメラのストリーミングチャンネル設定を取得し、解像度を変更するサンプルです。

## 前提

- リポジトリ直下の `.env` にカメラ接続情報を設定済みであること
- Windows 環境で `curl.exe` が利用できること
- 対象カメラで `ISAPI/Streaming/channels/{channelId}` の取得・更新が許可されていること

## 検証目的

前機種と後継機で PTZ 操作および画質変更 API に差異があるかを確認するためのサンプルです。画質変更は `GET /ISAPI/Streaming/channels/<ID>` で現在設定を取得し、`PUT /ISAPI/Streaming/channels/<ID>` で `videoResolutionWidth` / `videoResolutionHeight` を更新します。

2台を比較する場合は `.env.sample` を参考に、`.env` に `CAMERA_PREVIOUS_*` と `CAMERA_SUCCESSOR_*` を設定してください。

## 使い方

### PowerShell

現在の解像度を取得し、同じ値で PUT して書き込み権限まで確認します。

```powershell
.\解像度変更\set-resolution.ps1
```

解像度を指定して変更します。

```powershell
.\解像度変更\set-resolution.ps1 -Width 1280 -Height 720
```

チャンネル ID を指定する場合:

```powershell
.\解像度変更\set-resolution.ps1 -ChannelId 101 -Width 1920 -Height 1080
```

2台比較用の設定を使う場合:

```powershell
.\解像度変更\set-resolution.ps1 -Camera previous
.\解像度変更\set-resolution.ps1 -Camera successor
```

### JavaScript / Node.js

現在の解像度を取得し、同じ値で PUT して書き込み権限まで確認します。

```powershell
node .\解像度変更\set-resolution.js
```

解像度を指定して変更します。

```powershell
node .\解像度変更\set-resolution.js --width 1280 --height 720
```

チャンネル ID を指定する場合:

```powershell
node .\解像度変更\set-resolution.js --channel-id 101 --width 1920 --height 1080
```

2台比較用の設定を使う場合:

```powershell
node .\解像度変更\set-resolution.js --camera previous
node .\解像度変更\set-resolution.js --camera successor
```

### Python

現在の解像度を取得し、同じ値で PUT して書き込み権限まで確認します。

```powershell
python .\解像度変更\set-resolution.py
```

解像度を指定して変更します。

```powershell
python .\解像度変更\set-resolution.py --width 1280 --height 720
```

チャンネル ID を指定する場合:

```powershell
python .\解像度変更\set-resolution.py --channel-id 101 --width 1920 --height 1080
```

2台比較用の設定を使う場合:

```powershell
python .\解像度変更\set-resolution.py --camera previous
python .\解像度変更\set-resolution.py --camera successor
```

## 注意

- 解像度は機種やストリーム種別によって設定可能な値が異なります
- 変更後、映像配信が一時的に切断される場合があります
- 顧客提示時は `.env` の実 IP、ID、パスワードを含めないでください
