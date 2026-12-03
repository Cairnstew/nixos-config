# The model catalog: every model this repo knows, declared once.
#
# `hosts` is the placement decision — a model is served only on the hosts it
# lists. Add a host to the list (or a model to this file) and the backends pick
# it up; host configurations stay free of model lists.
#
# Moved here from `configurations/nixos/server/default.nix` (2026-12-03): same
# keys, same fields, same values. Consumers keep addressing the slash/colon
# normalised id (`hf.co-Lewdiculous-...`), which stays stable by decision.
{ lib, ... }:
let
  # Canonical Ollama Go templates, used for every local model because GGUF
  # metadata templates cannot be trusted here: lumimaid-8b v0.1 stores the
  # bare name `llama3` (renders literally), while the newer quants carry full
  # llama.cpp jinja (`{% %}`), which is not valid Go-template syntax and fails
  # `ollama create` at parse time. Pinning these removes all metadata
  # dependence; ST's per-request sampling (temp/top_p/penalties) is unaffected.
  llama3OllamaTemplate = ''
    {{- if .System }}<|start_header_id|>system<|end_header_id|>

    {{ .System }}<|eot_id|>{{ end }}{{ if .Prompt }}<|start_header_id|>user<|end_header_id|>

    {{ .Prompt }}<|eot_id|>{{ end }}<|start_header_id|>assistant<|end_header_id|>

    {{ .Response }}<|eot_id|>
  '';
  # NOTE 2026-10-31: an earlier revision put `{{ .Response }}</s>` inside each
  # branch; Ollama's template parser panicked at render time (`parse.Node is
  # nil, not *parse.ListNode*, HTTP 500 on every generate) for all four
  # Mistral-family models. Single `{{ .Response }}` outside the conditional
  # matches Ollama's own mistral template shape and renders correctly.
  mistralOllamaTemplate = ''
    {{- if .System }}<s>[INST] {{ .System }} {{ .Prompt }} [/INST]{{ else }}<s>[INST] {{ .Prompt }} [/INST]{{ end }} {{ .Response }}</s>
  '';
in
{
  my.llm.models.ollama = {
    "hf.co/Lewdiculous/DS-R1-Qwen3-8B-ArliAI-RpR-v4-Small-GGUF-IQ-Imatrix:Q4_K_M-imat" = {
      hosts = [ "server" ];
      name = "ArliAI DS-R1-Qwen3-8B RpR v4 (reasoning)";
      numCtx = 16000; # card: 16K training sequence length
      # Card "Recommended Samplers": temp 1.0 (was 0.6), topK 40 unchanged.
      temperature = 1.0;
      topP = 1.0; # desktop-proven for this model (was 0.95)
      topK = 40;
      # repeatPenalty 1.0 (= disabled): the card explicitly warns RpR v4
      # degrades with repetition-penalty samplers (even XTC/DRY). Was 1.1;
      # 1.0 rather than unset, because Ollama's own default is 1.1 and an
      # unset Modelfile would silently keep penalising. repeatLastN stays:
      # it only widens the window penalties would apply to.
      repeatPenalty = 1.0;
      repeatLastN = 2048;
      # NO template override: verified live 2026-10-31 that Ollama renders
      # this Qwen3 model correctly without one (native <think> reasoning
      # blocks). A ChatML template here would be wrong for Qwen3's native
      # CJK token format — do not add one without a generate roundtrip.
    };

    # Lumimaid-8B v0.1 (previous router primary). Local file: the repo holds
    # BOTH v1 and v2 Q6_K quants, so an `hf.co/...:Q6_K-imat` pull tag is
    # ambiguous — ggufPath pins the verified v2 file deterministically.
    # Usable name in ST/opencode: `lumimaid-8b` (no registry prefix, so the
    # safeName equals the tag and existing ST wiring keeps working).
    "lumimaid-8b" = {
      hosts = [ "server" ];
      name = "Lumimaid 8B v0.1 (local v2 Q6_K)";
      ggufPath = "/mnt/data/llama/lumimaid-8b-Q6_K-imat.gguf";
      numCtx = 8192; # == lumimaidContext in the server host config
      temperature = 0.9;
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048; # echo-fix parity with the old router flag
      template = llama3OllamaTemplate; # metadata stores bare `llama3`
    };

    # The remaining six pull straight from HF (single file per quant —
    # verified unambiguous 2026-10-31). Usable ST names are the
    # slash-normalised safeNames (e.g. hf.co-Lewdiculous-...); derived by the
    # registry, not hand-written.
    "hf.co/Lewdiculous/L3-8B-Stheno-v3.1-GGUF-IQ-Imatrix:Q6_K-imat" = {
      hosts = [ "server" ];
      name = "Stheno 8B v3.1 (Sao10K RP)";
      numCtx = 8192;
      temperature = 0.9;
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048;
      template = llama3OllamaTemplate; # metadata jinja is not Go syntax
    };
    "hf.co/Lewdiculous/Lumimaid-v0.2-8B-GGUF-IQ-Imatrix:Q6_K-imat" = {
      hosts = [ "server" ];
      name = "Lumimaid v0.2 8B (Llama 3.1)";
      numCtx = 8192;
      temperature = 0.8; # card note: lower temperatures for v0.2
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048;
      template = llama3OllamaTemplate;
    };
    "hf.co/Lewdiculous/Kunoichi-DPO-v2-7B-GGUF-Imatrix:Q6_K-imatrix" = {
      hosts = [ "server" ];
      name = "Kunoichi DPO v2 7B";
      numCtx = 8192;
      temperature = 0.9;
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048;
      template = mistralOllamaTemplate;
    };
    "hf.co/Lewdiculous/InfinityRP-v1-7B-GGUF-IQ-Imatrix:Q4_K_M-imat" = {
      hosts = [ "server" ];
      name = "InfinityRP v1 7B (anti-hallucination)";
      numCtx = 8192; # card states 8192 supported (metadata claims 32768)
      temperature = 0.9;
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048;
      template = mistralOllamaTemplate;
    };
    "hf.co/Lewdiculous/Captain-Eris_Violet-V0.420-12B-GGUF-ARM-Imatrix:Q4_K_M-imat" = {
      hosts = [ "server" ];
      name = "Captain Eris Violet 12B (Mistral Nemo)";
      numCtx = 8192;
      temperature = 0.9;
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048;
      template = mistralOllamaTemplate;
    };
    "hf.co/Lewdiculous/Lumimaid-v0.2-12B-GGUF-IQ-Imatrix:Q4_K_M-imat" = {
      hosts = [ "server" ];
      name = "Lumimaid v0.2 12B (Mistral Nemo)";
      numCtx = 8192;
      temperature = 0.9;
      topP = 0.95;
      topK = 40;
      repeatLastN = 2048;
      template = mistralOllamaTemplate;
    };
  };
}
