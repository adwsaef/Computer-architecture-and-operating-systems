#include "nand.h"
#include <errno.h>
#include <stdlib.h>

#define swap(x, y, T)                                                          \
  do {                                                                         \
    T __tmp = x;                                                               \
    x = y, y = __tmp;                                                          \
  } while (0)
#define max(x, y) (((x) > (y)) ? (x) : (y))

typedef struct vector_el {
  nand_t *val;
  unsigned gate;
} vector_el;

typedef struct vector_t {
  size_t size, capacity;
  vector_el *data;
} vector_t;

typedef struct vector_pos {
  vector_t *val;
  size_t pos;
} vector_pos;

typedef union { // Pointer to source of connection: nand or const bool.
  nand_t *gate;
  const bool *signal;
} source_pointer;

struct nand {
  source_pointer *input; // If origin_info[i] == NULL input[i] is
                         // const bool*, otherwise nand*.
  vector_pos *origin_info;
  vector_t output;
  size_t n;

  // Variables used in evaluation.
  size_t current_evaluation;
  ssize_t critical_length;
  bool evaluated_signal;
};

static void vector_init(vector_t *t) {
  t->size = 0;
  t->capacity = 0;
  t->data = NULL;
}

static bool vector_reserve(vector_t *t) {
  // If size == capacity, increase capacity. Returns false if failed.
  if (t->size == t->capacity) {

    vector_el *tmp =
        reallocarray(t->data, max(1, t->capacity * 2), sizeof(vector_el));
    if (tmp == NULL)
      return false;

    t->data = tmp;
    t->capacity = max(1, t->capacity * 2);
  }
  return true;
}

static void origin_info_update(vector_el t, size_t pos) {
  // Updates position of t to pos in nand.
  t.val->origin_info[t.gate].pos = pos;
}

static void origin_info_clear(vector_el t) {
  // Deletes information about t in nand.
  t.val->input[t.gate].gate = NULL;
}

static void vector_delete_update(vector_pos t, bool shrink_if_needed) {
  // Swap element with last one, and perform pop back.
  swap(t.val->data[t.pos], t.val->data[t.val->size - 1], vector_el);

  // Update pointers.
  origin_info_update(t.val->data[t.pos], t.pos);
  origin_info_clear(t.val->data[t.val->size - 1]);

  // Decrease capacity if needed to achieve amortized linear memory.
  --t.val->size;
  if (shrink_if_needed && t.val->size * 4 < t.val->capacity &&
      t.val->capacity >= 2) {
    t.val->capacity /= 2;
    t.val->data = reallocarray(t.val->data, t.val->capacity, sizeof(vector_el));
  }
}

static void vector_clear(vector_t *t) {
  while (t->size != 0)
    // I will free memory in the end for optimization.
    vector_delete_update((vector_pos) {t, 0}, false);

  free(t->data);
  t->data = NULL;
}

static void vector_push(vector_t *t, nand_t *val, unsigned gate) {
  // Creates last element, assumes size<capactiy.
  t->data[t->size].gate = gate;
  t->data[t->size].val = val;
  ++t->size;
}

nand_t *nand_new(unsigned n) {
  nand_t *tmp = (nand_t *)malloc(sizeof(nand_t));

  if (tmp == NULL) {
    errno = ENOMEM;
    return NULL;
  }

  tmp->input = (source_pointer *)malloc(sizeof(source_pointer) * n);
  tmp->origin_info = (vector_pos *)malloc(sizeof(vector_pos) * n);

  if (tmp->input == NULL || tmp->origin_info == NULL) {
    free(tmp->input);
    free(tmp->origin_info);
    free(tmp);
    errno = ENOMEM;
    return NULL;
  }
  // Enough memory.

  // Set initial values.
  tmp->current_evaluation = 0;
  tmp->critical_length = 0;
  tmp->evaluated_signal = false;
  tmp->n = n;
  vector_init(&tmp->output);
  for (size_t i = 0; i < tmp->n; ++i)
    tmp->input[i].gate = NULL, tmp->origin_info[i].val = NULL;
  return tmp;
}

static void nand_disconnect(nand_t *g, unsigned k) {
  // Nothing to disconnect.
  if (g->input[k].signal == NULL)
    return;

  // Disconnect boolean signal.
  if (g->origin_info[k].val == NULL) {
    g->input[k].signal = NULL;
    return;
  }

  // Disconnect nand.
  vector_delete_update(g->origin_info[k], true);
}

void nand_delete(nand_t *g) {
  if (g == NULL)
    return;

  // handle connections from me
  for (size_t i = 0; i < g->n; ++i)
    nand_disconnect(g, i);

  // handle connections towards me
  vector_clear(&g->output);

  free(g->input);
  free(g->origin_info);
  free(g);
}

static bool is_connected(nand_t *g_out, nand_t *g_in, unsigned k) {
  // Checks if g_out is connected to k-th input of g_in.

  if (g_in->input[k].signal == NULL || g_in->origin_info[k].val == NULL)
    return false;

  return g_in->origin_info[k].val == &g_out->output;
}

int nand_connect_nand(nand_t *g_out, nand_t *g_in, unsigned k) {
  if (g_out == NULL || g_in == NULL || k >= g_in->n) {
    errno = EINVAL;
    return -1;
  }

  // If connection already exists do nothing.
  if (is_connected(g_out, g_in, k))
    return 0;

  // Otherwise there will be one more connection with g_out as source, so
  // I may need more memory for his vector.

  if (vector_reserve(&g_out->output) == false) {
    // Failed to get it.
    errno = ENOMEM;
    return -1;
  }
  // I am able to do operation, so i can change state.

  nand_disconnect(g_in, k);

  // I have enough memory, becase vector_reserve was called.
  vector_push(&g_out->output, g_in, k);

  g_in->input[k].gate = g_out;
  g_in->origin_info[k].val = &g_out->output;
  g_in->origin_info[k].pos = g_out->output.size - 1;
  return 0;
}

int nand_connect_signal(bool const *s, nand_t *g, unsigned k) {
  if (g == NULL || s == NULL || k >= g->n) {
    errno = EINVAL;
    return -1;
  }

  nand_disconnect(g, k);

  // Update info in target.
  g->input[k].signal = s;
  g->origin_info[k].val = NULL;
  return 0;
}

static bool evaluate(nand_t *t, size_t evaluation_time) {
  // Returns true if succes, else false.
  // Evaluation_time-1, means calculation started, but not finished.
  // Evaluation_time, means finished.
  t->current_evaluation = evaluation_time - 1;
  ssize_t longest_path = 0;
  bool signal = true;

  for (size_t i = 0; i < t->n; ++i) {
    // no signal
    if (t->input[i].gate == NULL)
      return false;

    // boolean signal
    if (t->origin_info[i].val == NULL) {
      signal &= *t->input[i].signal;
      longest_path = max(longest_path, 1);
      continue;
    }

    // Depends on something not calculated yet - can't calculate.
    if ((t->input[i].gate)->current_evaluation == evaluation_time - 1)
      return false;

    // Descendant is already calculated or not visited yet,
    // if not visited proccess him.
    if (t->input[i].gate->current_evaluation != evaluation_time) {
      if (evaluate(t->input[i].gate, evaluation_time) == false) {
        return false;
      }
    }

    // Descendant signal is calculated.
    signal &= t->input[i].gate->evaluated_signal;
    longest_path = max(longest_path, 1 + t->input[i].gate->critical_length);
  }

  // Own signal is calculated - update and mark as finished.
  t->critical_length = longest_path;
  t->evaluated_signal = !signal;
  t->current_evaluation = evaluation_time;
  return true;
}

ssize_t nand_evaluate(nand_t **g, bool *s, size_t m) {
  static size_t evaluation_time = 0;

  if (g == NULL || s == NULL || m == 0) {
    errno = EINVAL;
    return -1;
  }

  for (size_t i = 0; i < m; ++i) {
    // Gate can't be empty.
    if (g[i] == NULL) {
      errno = EINVAL;
      return -1;
    }
  }

  // Every nand will be visited at most one time - I will set current_evaluation
  // as evaluation_time. It will not be entered again in this call. Evaluation
  // time is increased each time nand_evaluate is called (with correct args).
  evaluation_time += 2;
  for (size_t i = 0; i < m; ++i) {
    // If gate is already processed do nothing.
    if (g[i]->current_evaluation == evaluation_time)
      continue;

    if (evaluate(g[i], evaluation_time) == false) {
      errno = ECANCELED;
      return -1;
    }
  }

  // Evaluation succeded - fill s[], and calculate the longest critical path.
  ssize_t longest_critical = 0;
  for (size_t i = 0; i < m; ++i) {
    longest_critical = max(longest_critical, g[i]->critical_length);
    s[i] = g[i]->evaluated_signal;
  }
  return longest_critical;
}

ssize_t nand_fan_out(nand_t const *g) {
  if (g == NULL) {
    errno = EINVAL;
    return -1;
  }

  return (ssize_t)g->output.size;
}

void *nand_input(nand_t const *g, unsigned k) {
  if (g == NULL || k >= g->n) {
    errno = EINVAL;
    return NULL;
  }

  if (g->input[k].gate == NULL)
    errno = 0;

  return g->input[k].gate;
}

nand_t *nand_output(nand_t const *g, ssize_t k) {
  if (g == NULL || k < 0 || (size_t)k >= g->output.size)
    return NULL;

  return g->output.data[k].val;
}
