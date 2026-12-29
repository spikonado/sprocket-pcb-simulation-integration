// A linear resistor model `rtest` (model parameter `r`) implementing OSDI 0.3 by hand, since
// OpenVAF has no builds for every platform.
#include <stddef.h>

#include "osdi.h"

typedef struct {
	double r;
	bool r_given;
} Model;

typedef struct {
	double *jacobian[4];
	uint32_t node_mapping[2];
	bool collapsed[1];
	double g;
	double current[2];
} Instance;

static char *r_names[] = {"r"};

static OsdiParamOpvar params[] = {
	{.name = r_names, .description = "Resistance", .units = "Ohm", .flags = PARA_TY_REAL | PARA_KIND_MODEL},
};

static OsdiNode nodes[] = {
	{"a", "V", "A", offsetof(Instance, current[0]), UINT32_MAX, UINT32_MAX, UINT32_MAX, false},
	{"b", "V", "A", offsetof(Instance, current[1]), UINT32_MAX, UINT32_MAX, UINT32_MAX, false},
};

#define RESIST_CONST (JACOBIAN_ENTRY_RESIST | JACOBIAN_ENTRY_RESIST_CONST)

static OsdiJacobianEntry jacobian[] = {
	{{0, 0}, UINT32_MAX, RESIST_CONST},
	{{0, 1}, UINT32_MAX, RESIST_CONST},
	{{1, 0}, UINT32_MAX, RESIST_CONST},
	{{1, 1}, UINT32_MAX, RESIST_CONST},
};

static void *param_access(void *inst, void *model, uint32_t id, uint32_t flags) {
	(void)inst;
	Model *m = model;
	if (id != 0 || !m) {
		return NULL;
	}
	if (flags & ACCESS_FLAG_SET) {
		m->r_given = true;
	}
	return &m->r;
}

static void setup_model(void *handle, void *model, OsdiSimParas *sim, OsdiInitInfo *info) {
	(void)handle;
	(void)sim;
	Model *m = model;
	if (!m->r_given) {
		m->r = 1e3;
	}
	*info = (OsdiInitInfo){0};
}

static void setup_instance(void *handle, void *inst, void *model, double temperature,
                           uint32_t num_terminals, OsdiSimParas *sim, OsdiInitInfo *info) {
	(void)handle;
	(void)temperature;
	(void)num_terminals;
	(void)sim;
	((Instance *)inst)->g = 1 / ((Model *)model)->r;
	*info = (OsdiInitInfo){0};
}

static uint32_t eval(void *handle, void *inst, const void *model, const OsdiSimInfo *info) {
	(void)handle;
	(void)model;
	Instance *i = inst;
	double v = info->prev_solve[i->node_mapping[0]] - info->prev_solve[i->node_mapping[1]];
	i->current[0] = i->g * v;
	i->current[1] = -i->g * v;
	return 0;
}

static void load_residual_resist(void *inst, void *model, double *dst) {
	(void)model;
	Instance *i = inst;
	dst[i->node_mapping[0]] += i->current[0];
	dst[i->node_mapping[1]] += i->current[1];
}

static void load_jacobian_resist(void *inst, void *model) {
	(void)model;
	Instance *i = inst;
	*i->jacobian[0] += i->g;
	*i->jacobian[1] -= i->g;
	*i->jacobian[2] -= i->g;
	*i->jacobian[3] += i->g;
}

static void load_jacobian_tran(void *inst, void *model, double alpha) {
	(void)alpha;
	load_jacobian_resist(inst, model);
}

// A linear resistor's SPICE right-hand side, J*v - i(v), is zero, and it stores no charge.
static void load_nothing(void *inst, void *model, double *dst) {
	(void)inst;
	(void)model;
	(void)dst;
}

static void load_spice_rhs_dc(void *inst, void *model, double *dst, double *prev_solve) {
	(void)prev_solve;
	load_nothing(inst, model, dst);
}

static void load_spice_rhs_tran(void *inst, void *model, double *dst, double *prev_solve,
                                double alpha) {
	(void)prev_solve;
	(void)alpha;
	load_nothing(inst, model, dst);
}

static void load_jacobian_react(void *inst, void *model, double alpha) {
	(void)inst;
	(void)model;
	(void)alpha;
}

static void load_noise(void *inst, void *model, double freq, double *noise_dens) {
	(void)inst;
	(void)model;
	(void)freq;
	(void)noise_dens;
}

uint32_t OSDI_VERSION_MAJOR = OSDI_VERSION_MAJOR_CURR;
uint32_t OSDI_VERSION_MINOR = OSDI_VERSION_MINOR_CURR;
uint32_t OSDI_NUM_DESCRIPTORS = 1;

OsdiDescriptor OSDI_DESCRIPTORS[] = {{
	.name = "rtest",
	.num_nodes = 2,
	.num_terminals = 2,
	.nodes = nodes,
	.num_jacobian_entries = 4,
	.jacobian_entries = jacobian,
	.collapsed_offset = offsetof(Instance, collapsed),
	.num_params = 1,
	.param_opvar = params,
	.node_mapping_offset = offsetof(Instance, node_mapping),
	.jacobian_ptr_resist_offset = offsetof(Instance, jacobian),
	.bound_step_offset = UINT32_MAX,
	.instance_size = sizeof(Instance),
	.model_size = sizeof(Model),
	.access = param_access,
	.setup_model = setup_model,
	.setup_instance = setup_instance,
	.eval = eval,
	.load_noise = load_noise,
	.load_residual_resist = load_residual_resist,
	.load_residual_react = load_nothing,
	.load_limit_rhs_resist = load_nothing,
	.load_limit_rhs_react = load_nothing,
	.load_spice_rhs_dc = load_spice_rhs_dc,
	.load_spice_rhs_tran = load_spice_rhs_tran,
	.load_jacobian_resist = load_jacobian_resist,
	.load_jacobian_react = load_jacobian_react,
	.load_jacobian_tran = load_jacobian_tran,
}};
