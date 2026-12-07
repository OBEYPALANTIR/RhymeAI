#include "rn-completion.h"

#include <cassert>

// Stand-ins for build metadata and the unused sampler in the host link.
int LLAMA_BUILD_NUMBER = 0;
const char *LLAMA_COMMIT = "test";

void common_sampler_free(common_sampler *) {
    assert(false);
}

int main() {
    rnllama::llama_rn_context_completion completion(nullptr);
    completion.embd = {10, 20, 30};
    completion.n_past = 0;
    completion.is_interrupted.store(true);
    completion.endCompletion();
    assert(completion.embd.empty());

    completion.embd = {10, 20, 30};
    completion.n_past = 2;
    completion.decode_failed = true;
    completion.endCompletion();
    assert((completion.embd == std::vector<llama_token>{10, 20}));

    completion.embd = {10, 20, 30};
    completion.n_past = 3;
    completion.endCompletion();
    assert((completion.embd == std::vector<llama_token>{10, 20, 30}));
}
