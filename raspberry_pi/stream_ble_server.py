"""
Raspberry Pi side BLE streamer (concept implementation).

Requirements:
1. Pi runs YOLO pothole detection and produces annotated frames.
2. This script encodes each frame to JPEG and pushes as BLE notifications.
3. iOS app subscribes to the notification characteristic and rebuilds frames.

Note: BLE throughput is limited. Lower resolution/fps is required (e.g. 320x240 @ 2~5 FPS).
"""

import struct
import time
from typing import Iterable

import cv2


SERVICE_UUID = "a0f1d201-7b06-4f7d-ac4c-7b4e43f20001"
CHARACTERISTIC_UUID = "a0f1d202-7b06-4f7d-ac4c-7b4e43f20001"
MTU_PAYLOAD = 180  # conservative payload bytes per notification


def encode_frame(frame) -> bytes:
    """Encode OpenCV frame to JPEG bytes."""
    ok, encoded = cv2.imencode(".jpg", frame, [int(cv2.IMWRITE_JPEG_QUALITY), 60])
    if not ok:
        raise RuntimeError("Failed to encode frame")
    return encoded.tobytes()


def split_for_ble(frame_data: bytes) -> Iterable[bytes]:
    """Frame format: 4-byte big-endian length + jpeg bytes, then chunk by MTU payload."""
    packet = struct.pack(">I", len(frame_data)) + frame_data
    for i in range(0, len(packet), MTU_PAYLOAD):
        yield packet[i : i + MTU_PAYLOAD]


class DummyBleNotifier:
    """Replace with your BlueZ GATT notify implementation."""

    def notify(self, chunk: bytes) -> None:
        # TODO: integrate with BlueZ dbus GATT characteristic notify API.
        # This placeholder keeps the protocol clear and testable.
        _ = chunk


def yolo_annotated_frames(camera_index: int = 0):
    """
    Example frame source. Replace this with your real YOLO pothole pipeline:
      - capture frame
      - run model
      - draw bounding boxes/labels
      - yield annotated frame
    """
    cap = cv2.VideoCapture(camera_index)
    if not cap.isOpened():
        raise RuntimeError("Cannot open camera")

    try:
        while True:
            ok, frame = cap.read()
            if not ok:
                break

            # Placeholder annotation for demo
            cv2.putText(
                frame,
                "YOLO pothole detect running",
                (12, 30),
                cv2.FONT_HERSHEY_SIMPLEX,
                0.7,
                (0, 255, 0),
                2,
            )
            yield frame
    finally:
        cap.release()


def main() -> None:
    ble = DummyBleNotifier()
    target_fps = 3
    frame_interval = 1.0 / target_fps

    for frame in yolo_annotated_frames():
        started = time.time()
        frame_jpeg = encode_frame(frame)

        for chunk in split_for_ble(frame_jpeg):
            ble.notify(chunk)

        elapsed = time.time() - started
        if elapsed < frame_interval:
            time.sleep(frame_interval - elapsed)


if __name__ == "__main__":
    main()
