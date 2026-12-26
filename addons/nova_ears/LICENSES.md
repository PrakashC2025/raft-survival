# What NOVA's ears are made of

- `libonnxruntime.so` – ONNX Runtime 1.17.1 (Microsoft), MIT License
- `audio/ears/*` – English speech model `stt_en_conformer_ctc_small` by NVIDIA NeMo (CC BY 4.0), as the int8 ONNX file of the sherpa-onnx project (Apache License 2.0)
- `audio/ears_ta/*` – Tamil speech model IndicConformer by AI4Bharat (MIT License), as an int8 ONNX file for sherpa-onnx
- `libnova_ears.*.so` – this game's own small bridge, source in `tools/nova_ears/`
