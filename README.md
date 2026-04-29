# kws_demo

Minimal cross-platform on-device **Keyword Spotting (KWS)** demo for iOS and Android, in a single Flutter codebase.

The demo uses **Picovoice Porcupine** as the runtime engine because it is the shortest path to a working "always-listening" wake-word app on both platforms — one Dart file, real-time streaming inference, no audio plumbing to write yourself. The README also walks through the **state-of-the-art research landscape** and shows how to swap Porcupine out for a fully open-source pipeline (BC-ResNet / openWakeWord on ONNX Runtime or LiteRT) if you want zero vendor lock-in.

---

## Quick start

1. **Get a free AccessKey** at [console.picovoice.ai](https://console.picovoice.ai/) (free tier is sufficient for personal use).
2. **Install deps**:
   ```bash
   flutter pub get
   ```
3. **Run** on a real device (mic doesn't work on simulators):
   ```bash
   flutter run --dart-define=PICOVOICE_ACCESS_KEY=YOUR_KEY_HERE
   ```
   Or run without the flag and paste the key into the in-app TextField.
4. Tap **Start listening** and say one of: `porcupine`, `bumblebee`, `computer`, `jarvis`, `hey google`, `hey siri`, `alexa`.

Permissions:
- iOS: `NSMicrophoneUsageDescription` is set in `ios/Runner/Info.plist`.
- Android: `RECORD_AUDIO` is set in `android/app/src/main/AndroidManifest.xml`. `minSdk = 24`.

---

## What is KWS?

Keyword Spotting (a.k.a. wake-word detection) is the task of continuously listening to a microphone stream and firing an event the moment a small set of target words is spoken. Two hard constraints make it different from generic ASR:

- **Always-on** — must run for hours on battery without draining it.
- **Low latency** — detection within ~100–200 ms of utterance end, with very few false alarms (~1 per 10 hours under noise is the production bar).

The standard pipeline:
```
mic PCM → frame (25 ms) → log-mel spectrogram (40 bins) → tiny CNN/Transformer → posterior → smoothing → trigger
```

---

## SOTA models (research landscape)

Benchmarks below are on **Google Speech Commands v2** (12-class), the de-facto KWS test set.

| Model | Year | Params | Acc (V2) | Notes |
|---|---|---|---|---|
| **DS-CNN** | 2017 | ~24 K | 94–95% | Depthwise-separable CNN, the long-time mobile baseline. |
| **MatchboxNet** | 2020 | ~140 K | 97.6% | NVIDIA's 1D depthwise-separable conv stack. |
| **Keyword Transformer (KWT-3)** | 2021 | ~5.4 M | 98.5% | Pure self-attention; large but very accurate. |
| **BC-ResNet-8** | 2021 (Qualcomm) | ~321 K | **98.0%** | Broadcasted residual learning — splits 2D conv into 1D temporal + 1D frequency. **The most-cited mobile SOTA and a strong default.** |
| **QMatchboxNet** | 2024 | ~30 K | 96.2% | Quaternion variant — 4× param compression. |
| **Keyword Mamba** | 2025 | <100 K | beats BC-ResNet at equal params | State-space sequence model (Mamba); newest entrant, gaining traction. |

Surveys: [Advances in Small-Footprint KWS, arXiv 2506.11169 (2025)](https://arxiv.org/html/2506.11169v1).

**Takeaway:** BC-ResNet remains the practical default in 2026 — small, accurate, well-documented, with [reference PyTorch code from Qualcomm](https://github.com/Qualcomm-AI-research/bcresnet). Mamba-based models are the rising challenger; KWT is best when accuracy matters more than model size.

---

## SOTA *production* approach (the "how")

Academic accuracy on a clean dataset is only step one. The pipeline that actually ships on phones looks like this:

### 1. Model
- Start from BC-ResNet (good open reference) or train your own with PyTorch / [NeMo](https://github.com/NVIDIA/NeMo).
- For custom keywords with little data, fine-tune from a pretrained embedding (e.g. NVIDIA's MatchboxNet checkpoints, or the openWakeWord embedding model derived from Google's `speech_embedding`).

### 2. Training tricks that matter
- **Heavy augmentation**: SpecAugment, room-impulse-response convolution, MUSAN noise mixing, speed perturbation, gain jitter.
- **Negative mining**: train against thousands of hours of "not the keyword" speech (LibriSpeech, Common Voice).
- **Knowledge distillation** from a large teacher into the small on-device student.
- **Quantization-aware training (QAT)** to int8 — non-negotiable for ARM efficiency.
- **Streaming-aware training**: train on short overlapping windows so the deployed model behaves well frame-by-frame.

### 3. Inference runtime (on device)

| Runtime | Best for | iOS | Android | Notes |
|---|---|---|---|---|
| **LiteRT (ex-TensorFlow Lite)** | Production Android, decent iOS | via CocoaPods | first-class | NNAPI / GPU / Hexagon delegates. Default Google answer. |
| **ONNX Runtime Mobile** | Cross-platform parity | via CocoaPods | first-class | CoreML EP on iOS, NNAPI/QNN EP on Android. Best when you want one model artifact across platforms. |
| **Core ML (iOS only)** | Best iOS perf | yes | — | Convert with `coremltools`. ANE acceleration when ops are supported. |
| **ExecuTorch (PyTorch)** | Newer, growing | yes | yes | Meta's mobile runtime. Promising but less mature than LiteRT/ORT for KWS today. |

For a single-codebase Flutter/RN app, **ONNX Runtime Mobile** is the SOTA pragmatic choice: train once in PyTorch → export ONNX → ship one model file → use platform-specific execution providers (CoreML/NNAPI) for hardware accel.

### 4. Audio + framing
- 16 kHz mono PCM, 25 ms windows, 10 ms hop.
- 40-bin log-mel spectrogram (or MFCC) computed on-device.
- A 1 s rolling buffer is enough context for short keywords.

### 5. Post-processing
- Exponential smoothing of posteriors over ~5–10 frames.
- Per-class threshold (often calibrated against measured FAR target, e.g. 1/10 h).
- Cooldown window (~500 ms) after a trigger to avoid double-fires.

### 6. Battery
- Run inference on a low-power core or DSP if available.
- Two-stage cascade: cheap VAD or energy gate first, full model only when speech is plausible.
- Aim for <5% sustained CPU on a mid-range phone for always-on listening.

---

## Off-the-shelf engines (skip steps 1–5)

| Engine | License | Cross-platform | Notes |
|---|---|---|---|
| **Picovoice Porcupine** *(used here)* | Commercial, free dev tier | iOS, Android, RN, Flutter, Web, embedded | 97%+ detection, <1 false alarm / 10 h. Custom keywords trainable in their console. Background listening supported on both platforms. The pragmatic default. |
| **openWakeWord** | Apache-2.0 | ONNX → anywhere | Open-source, ML-knowledge-required to train custom words. Popular in Home Assistant. Often beats Porcupine on its training distribution. |
| **Snowboy** | Discontinued | — | Don't use — repo archived 2020. |
| **Vosk small / SpeechBrain KWS** | Open | yes | Much heavier; not really small-footprint KWS. |

---

## Swap Porcupine out for an open-source pipeline

If you want to remove the AccessKey dependency, here is the SOTA open-source path with this same Flutter shell:

1. **Get a model**:
   - Train BC-ResNet on Google Speech Commands following [Qualcomm's reference](https://github.com/Qualcomm-AI-research/bcresnet).
   - Or grab a pretrained [openWakeWord ONNX model](https://github.com/dscripka/openWakeWord) for "alexa", "hey jarvis", etc.
2. **Export to ONNX**, quantize int8.
3. **Replace the engine in `lib/main.dart`**:
   - Drop `porcupine_flutter`. Add `onnxruntime` (Flutter package) + `flutter_sound` or `record` for raw mic frames.
   - On each ~80 ms audio chunk: compute log-mel features (port of `librosa.feature.melspectrogram`), feed `[1, 40, 100]` tensor to the ONNX session, threshold the posterior.
4. **Wire CoreML / NNAPI** execution providers via `OrtSessionOptions` for hardware accel.

This gives you a fully open, vendor-free KWS demo at the cost of ~200 extra lines of Dart for audio handling and feature extraction. Porcupine wraps all of that.

---

## Project layout

```
lib/main.dart                                  # single-file Flutter app
ios/Runner/Info.plist                          # NSMicrophoneUsageDescription
android/app/src/main/AndroidManifest.xml       # RECORD_AUDIO
android/app/build.gradle.kts                   # minSdk = 24
pubspec.yaml                                   # porcupine_flutter + permission_handler
```

---

## License

MIT. Porcupine itself is governed by Picovoice's [terms](https://picovoice.ai/terms-of-service/).
