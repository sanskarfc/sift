# Third-party notices

Sift is MIT licensed. It includes or downloads the following, under their own licences.

## FluidUse (code, included)

`Sources/SiftCore/Index/Embedding/GemmaTokenizer.swift` is adapted from
[FluidUse](https://github.com/FluidInference/FluidUse) (`Sources/FluidUse/EmbeddingGemma2/EmbeddingGemma2Tokenizer.swift`,
commit b51f7ad), and the input layout and packing in `GemmaCoreML.swift` follow its `EmbeddingGemma2Manager.swift`.
Copyright FluidInference. Licensed under the Apache License, Version 2.0: http://www.apache.org/licenses/LICENSE-2.0.
Changes: renamed, made internal, errors mapped to Sift's, synchronous prediction, output checks.

## EmbeddingGemma 2 (model, downloaded on request, not in the app)

Better search downloads Google's EmbeddingGemma 2 text encoder, converted to Core ML by FluidInference
(`FluidInference/embeddinggemma-2-coreml`, from `google/embeddinggemma-2`), and republished unchanged as a release
asset of this repository with its `LICENSE` and `NOTICE`. Licensed under the Apache License, Version 2.0.
