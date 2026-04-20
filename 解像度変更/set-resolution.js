const { execFileSync } = require("node:child_process");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");

function parseArgs(argv) {
  const args = {
    channelId: "101",
    envPath: path.resolve(__dirname, "..", ".env"),
    camera: "",
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    const next = argv[i + 1];

    if (arg === "--width") {
      args.width = Number.parseInt(next, 10);
      i += 1;
    } else if (arg === "--height") {
      args.height = Number.parseInt(next, 10);
      i += 1;
    } else if (arg === "--channel-id") {
      args.channelId = next;
      i += 1;
    } else if (arg === "--env") {
      args.envPath = path.resolve(next);
      i += 1;
    } else if (arg === "--camera") {
      args.camera = next;
      i += 1;
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }

  return args;
}

function readDotEnv(envPath) {
  if (!fs.existsSync(envPath)) {
    throw new Error(`.env file was not found: ${envPath}`);
  }

  const values = {};
  const lines = fs.readFileSync(envPath, "utf8").split(/\r?\n/);

  for (const line of lines) {
    const trimmed = line.trim();
    if (!trimmed || trimmed.startsWith("#") || !trimmed.includes("=")) {
      continue;
    }

    const index = trimmed.indexOf("=");
    const key = trimmed.slice(0, index).trim();
    let value = trimmed.slice(index + 1).trim();

    if (
      (value.startsWith('"') && value.endsWith('"')) ||
      (value.startsWith("'") && value.endsWith("'"))
    ) {
      value = value.slice(1, -1);
    }

    values[key] = value;
  }

  return values;
}

function cameraPrefix(camera) {
  return camera ? `CAMERA_${camera.toUpperCase().replace(/[^A-Z0-9]+/g, "_")}` : "CAMERA";
}

function envValue(values, camera, key) {
  const prefix = cameraPrefix(camera);
  if (camera) {
    return values[`${prefix}_${key}`];
  }

  return values[`CAMERA_${key}`];
}

function required(values, camera, key) {
  const value = envValue(values, camera, key);
  if (!value) {
    throw new Error(`Required environment value is missing: ${cameraPrefix(camera)}_${key}`);
  }

  return value;
}

function invokeCurl({ method, url, username, password, bodyFile }) {
  const curlArgs = [
    "--silent",
    "--show-error",
    "--fail-with-body",
    "--digest",
    "--user",
    `${username}:${password}`,
    "--request",
    method,
  ];

  if (bodyFile) {
    curlArgs.push("--header", "Content-Type: application/xml", "--data-binary", `@${bodyFile}`);
  }

  curlArgs.push(url);

  return execFileSync("curl.exe", curlArgs, { encoding: "utf8" });
}

function findResolution(xml) {
  const widthMatch = xml.match(/<(?:[^:>]+:)?(?:videoResolutionWidth|resolutionWidth)\b[^>]*>([^<]+)<\/(?:[^:>]+:)?(?:videoResolutionWidth|resolutionWidth)>/);
  const heightMatch = xml.match(/<(?:[^:>]+:)?(?:videoResolutionHeight|resolutionHeight)\b[^>]*>([^<]+)<\/(?:[^:>]+:)?(?:videoResolutionHeight|resolutionHeight)>/);

  if (!widthMatch || !heightMatch) {
    throw new Error("Resolution nodes were not found in the channel XML.");
  }

  return {
    width: Number.parseInt(widthMatch[1], 10),
    height: Number.parseInt(heightMatch[1], 10),
  };
}

function replaceResolution(xml, width, height) {
  const updatedWidth = xml.replace(
    /(<(?:[^:>]+:)?(?:videoResolutionWidth|resolutionWidth)\b[^>]*>)([^<]+)(<\/(?:[^:>]+:)?(?:videoResolutionWidth|resolutionWidth)>)/,
    `$1${width}$3`,
  );

  return updatedWidth.replace(
    /(<(?:[^:>]+:)?(?:videoResolutionHeight|resolutionHeight)\b[^>]*>)([^<]+)(<\/(?:[^:>]+:)?(?:videoResolutionHeight|resolutionHeight)>)/,
    `$1${height}$3`,
  );
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  const env = readDotEnv(args.envPath);

  const protocol = required(env, args.camera, "PROTOCOL");
  const host = required(env, args.camera, "HOST");
  const port = required(env, args.camera, "PORT");
  const username = required(env, args.camera, "USERNAME");
  const password = required(env, args.camera, "PASSWORD");
  const basePath = envValue(env, args.camera, "BASE_PATH") || "/ISAPI";

  const baseUrl = `${protocol}://${host}:${port}/${basePath.replace(/^\/|\/$/g, "")}`;
  const channelUrl = `${baseUrl}/Streaming/channels/${args.channelId}`;

  console.log(`Camera: ${args.camera || "default"}`);
  console.log(`GET channel ${args.channelId}`);
  const currentXml = invokeCurl({ method: "GET", url: channelUrl, username, password });
  const current = findResolution(currentXml);

  const width = args.width ?? current.width;
  const height = args.height ?? current.height;
  const updatedXml = replaceResolution(currentXml, width, height);
  const tempFile = path.join(os.tmpdir(), `isapi-resolution-${Date.now()}.xml`);

  try {
    fs.writeFileSync(tempFile, updatedXml, "utf8");

    console.log(`Current resolution: ${current.width}x${current.height}`);
    console.log(`PUT resolution: ${width}x${height}`);
    invokeCurl({ method: "PUT", url: channelUrl, username, password, bodyFile: tempFile });

    const verifiedXml = invokeCurl({ method: "GET", url: channelUrl, username, password });
    const verified = findResolution(verifiedXml);

    console.log(`Updated resolution: ${verified.width}x${verified.height}`);

    if (verified.width !== width || verified.height !== height) {
      throw new Error("Resolution update was accepted but the value did not match after verification.");
    }

    console.log("Resolution update verified.");
  } finally {
    if (fs.existsSync(tempFile)) {
      fs.rmSync(tempFile, { force: true });
    }
  }
}

main();
