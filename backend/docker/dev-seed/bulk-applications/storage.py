"""Upload restricted bulk CV PDFs to the backend's Cloudinary account."""

import base64
import hashlib
import json
import os
import re
import time
from urllib.error import HTTPError
from urllib.parse import quote, urlencode
from urllib.request import Request, urlopen
from uuid import uuid4

TOKEN_ACCESS = [{"access_type": "token"}]


def upload_all(files):
    cloud, key, secret = [
        os.environ.get(f"CLOUDINARY_{name}", "")
        for name in ("CLOUD_NAME", "API_KEY", "API_SECRET")
    ]
    if not re.fullmatch(r"[A-Za-z0-9_-]+", cloud) or not key or not secret:
        raise ValueError(
            "set CLOUDINARY_CLOUD_NAME, CLOUDINARY_API_KEY and CLOUDINARY_API_SECRET "
            "for the Cloudinary account configured in the local backend"
        )
    base = f"https://api.cloudinary.com/v1_1/{cloud}"
    for index, (cv, pdf) in enumerate(files, 1):
        upload(base, key, secret, cv, pdf)
        if index == 1:
            # Probe the same signed download endpoint/type as the Java CV adapter before
            # uploading the rest or inserting records with keys the app cannot read.
            verify_signed_download(base, key, secret, cv)
        if index % 20 == 0 or index == len(files):
            print(f"Verified {index}/{len(files)} Cloudinary CV uploads.", flush=True)


def sign(parameters, secret):
    unsigned = "&".join(f"{name}={value}" for name, value in sorted(parameters.items()))
    return hashlib.sha256((unsigned + secret).encode()).hexdigest()


def upload(base, key, secret, cv, pdf):
    parameters = {
        "access_control": json.dumps(TOKEN_ACCESS, separators=(",", ":")),
        "overwrite": "false",
        "public_id": cv["storageKey"],
        "timestamp": str(int(time.time())),
    }
    fields = {**parameters, "api_key": key, "signature": sign(parameters, secret)}
    boundary = uuid4().hex
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode()
        for name, value in fields.items()
    ]
    parts += [
        f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{cv["fileName"]}"\r\n'
        "Content-Type: application/pdf\r\n\r\n".encode(),
        pdf,
        f"\r\n--{boundary}--\r\n".encode(),
    ]
    request = Request(
        base + "/image/upload",
        b"".join(parts),
        {"Content-Type": f"multipart/form-data; boundary={boundary}"},
    )
    try:
        with urlopen(request, timeout=30) as response:
            asset = json.load(response)
        if "access_control" not in asset:
            # Overwrite=false can return a compact response for an existing asset.
            credentials = base64.b64encode(f"{key}:{secret}".encode()).decode()
            public_id = quote(cv["storageKey"], safe="")
            lookup = Request(
                base + f"/resources/image/upload/{public_id}",
                headers={"Authorization": f"Basic {credentials}"},
            )
            with urlopen(lookup, timeout=30) as response:
                asset = json.load(response)
    except HTTPError as error:
        raise RuntimeError(
            f"Cloudinary upload/lookup for {cv['fileName']} returned HTTP {error.code}"
        ) from None
    expected = {
        "public_id": cv["storageKey"],
        "resource_type": "image",
        "format": "pdf",
        "type": "upload",
        "access_control": TOKEN_ACCESS,
        "bytes": cv["size"],
    }
    if any(asset.get(field) != value for field, value in expected.items()):
        raise ValueError(
            f"Cloudinary did not confirm restricted PDF metadata for {cv['fileName']}"
        )


def verify_signed_download(base, key, secret, cv):
    now = int(time.time())
    parameters = {
        "public_id": cv["storageKey"],
        "type": "upload",
        "format": "pdf",
        "timestamp": str(now),
        "expires_at": str(now + 60),
    }
    query = urlencode(
        {**parameters, "api_key": key, "signature": sign(parameters, secret)}
    )
    try:
        with urlopen(base + "/image/download?" + query, timeout=30) as response:
            received = response.read(cv["size"] + 1)
    except HTTPError as error:
        raise RuntimeError(
            f"Cloudinary signed PDF download returned HTTP {error.code}; "
            "confirm that the configured account permits protected PDF API reads"
        ) from None
    if hashlib.sha256(received).hexdigest() != cv["sha256"]:
        raise ValueError("Cloudinary signed PDF download did not match the prepared CV")
