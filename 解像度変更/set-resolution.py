import argparse
import os
import tempfile
import urllib.error
import urllib.request
import xml.etree.ElementTree as ET


def read_dotenv(path):
    if not os.path.exists(path):
        raise FileNotFoundError(f".env file was not found: {path}")

    values = {}
    with open(path, "r", encoding="utf-8") as file:
        for line in file:
            trimmed = line.strip()
            if not trimmed or trimmed.startswith("#") or "=" not in trimmed:
                continue

            key, value = trimmed.split("=", 1)
            value = value.strip()
            if (value.startswith('"') and value.endswith('"')) or (
                value.startswith("'") and value.endswith("'")
            ):
                value = value[1:-1]

            values[key.strip()] = value

    return values


def required(values, key):
    value = values.get(key)
    if not value:
        raise ValueError(f"Required environment value is missing: {key}")
    return value


def camera_prefix(camera):
    if not camera:
        return "CAMERA"
    normalized = "".join(char if char.isalnum() else "_" for char in camera.upper())
    return f"CAMERA_{normalized}"


def env_value(values, camera, key):
    prefix = camera_prefix(camera)
    if camera:
        return values.get(f"{prefix}_{key}")
    return values.get(f"CAMERA_{key}")


def required_camera_value(values, camera, key):
    value = env_value(values, camera, key)
    if not value:
        raise ValueError(f"Required environment value is missing: {camera_prefix(camera)}_{key}")
    return value


def invoke_isapi(method, url, username, password, body=None):
    password_manager = urllib.request.HTTPPasswordMgrWithDefaultRealm()
    password_manager.add_password(None, url, username, password)
    opener = urllib.request.build_opener(
        urllib.request.HTTPDigestAuthHandler(password_manager),
        urllib.request.HTTPBasicAuthHandler(password_manager),
    )

    headers = {}
    data = None
    if body is not None:
        headers["Content-Type"] = "application/xml"
        data = body.encode("utf-8")

    request = urllib.request.Request(url, data=data, headers=headers, method=method)

    try:
        with opener.open(request, timeout=10) as response:
            return response.read().decode("utf-8")
    except urllib.error.HTTPError as error:
        detail = error.read().decode("utf-8", errors="replace")
        raise RuntimeError(f"HTTP {error.code}: {detail}") from error


def local_name(tag):
    return tag.rsplit("}", 1)[-1]


def find_resolution_nodes(root):
    width_names = {"videoResolutionWidth", "resolutionWidth"}
    height_names = {"videoResolutionHeight", "resolutionHeight"}
    width_node = None
    height_node = None

    for node in root.iter():
        name = local_name(node.tag)
        if name in width_names and width_node is None:
            width_node = node
        elif name in height_names and height_node is None:
            height_node = node

    if width_node is None or height_node is None:
        raise RuntimeError("Resolution nodes were not found in the channel XML.")

    return width_node, height_node


def main():
    parser = argparse.ArgumentParser(description="Change ISAPI streaming channel resolution.")
    parser.add_argument("--width", type=int)
    parser.add_argument("--height", type=int)
    parser.add_argument("--channel-id", default="101")
    parser.add_argument("--camera", default="")
    parser.add_argument(
        "--env",
        default=os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".env")),
    )
    args = parser.parse_args()

    env = read_dotenv(args.env)
    protocol = required_camera_value(env, args.camera, "PROTOCOL")
    host = required_camera_value(env, args.camera, "HOST")
    port = required_camera_value(env, args.camera, "PORT")
    username = required_camera_value(env, args.camera, "USERNAME")
    password = required_camera_value(env, args.camera, "PASSWORD")
    base_path = env_value(env, args.camera, "BASE_PATH") or "/ISAPI"

    base_url = f"{protocol}://{host}:{port}/{base_path.strip('/')}"
    channel_url = f"{base_url}/Streaming/channels/{args.channel_id}"

    print(f"Camera: {args.camera or 'default'}")
    print(f"GET channel {args.channel_id}")
    current_xml = invoke_isapi("GET", channel_url, username, password)
    root = ET.fromstring(current_xml)
    width_node, height_node = find_resolution_nodes(root)

    current_width = int(width_node.text)
    current_height = int(height_node.text)
    width = args.width if args.width is not None else current_width
    height = args.height if args.height is not None else current_height

    width_node.text = str(width)
    height_node.text = str(height)
    updated_body = ET.tostring(root, encoding="unicode")

    with tempfile.NamedTemporaryFile("w", encoding="utf-8", delete=False, suffix=".xml") as file:
        file.write(updated_body)
        temp_path = file.name

    try:
        print(f"Current resolution: {current_width}x{current_height}")
        print(f"PUT resolution: {width}x{height}")
        with open(temp_path, "r", encoding="utf-8") as file:
            invoke_isapi("PUT", channel_url, username, password, file.read())

        verified_xml = invoke_isapi("GET", channel_url, username, password)
        verified_root = ET.fromstring(verified_xml)
        verified_width_node, verified_height_node = find_resolution_nodes(verified_root)
        verified_width = int(verified_width_node.text)
        verified_height = int(verified_height_node.text)

        print(f"Updated resolution: {verified_width}x{verified_height}")

        if verified_width != width or verified_height != height:
            raise RuntimeError(
                "Resolution update was accepted but the value did not match after verification."
            )

        print("Resolution update verified.")
    finally:
        if os.path.exists(temp_path):
            os.remove(temp_path)


if __name__ == "__main__":
    main()
