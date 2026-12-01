# IEEE Cold Plate Design Competition
# 2.5D depth-averaged MOOSE simulation of the bottom left quadrant of the fin design domain. 
# The vertical centerline is represented as a simplified outlet boundary.
rho = {{ rho }}                         # kg/m^3
mu = {{ mu }}                           # Pa*s
k = {{ k }}                             # W/(m*K) 
cp = {{ cp }}                           # J/(kg*K)

[Mesh]
    [gen]
        type = FileMeshGenerator
        file = '{{ mesh_name }}'
    []
[]

[Variables]
    [velocity]
        family = LAGRANGE_VEC
        order = FIRST
        block = Fluid
    []
    [p]
        family = LAGRANGE
        order = FIRST
        block = Fluid
    []
    [T_f]
        family = LAGRANGE
        order = FIRST
        block = Fluid
    []
    [T_b]
        family = LAGRANGE
        order = FIRST
        block = 'Fluid Solid'
    []
[]

[Kernels]
    # Steady incompressible flow, fluid block only
    [mass]
        type = INSADMass
        variable = p
        block = Fluid
    []
    [mass_pspg]
        type = INSADMassPSPG
        variable = p
        block = Fluid
    []
    [momentum_advection]
        type = INSADMomentumAdvection
        variable = velocity
        block = Fluid
    []
    [momentum_viscous]
        type = INSADMomentumViscous
        variable = velocity
        block = Fluid
    []
    [momentum_pressure]
        type = INSADMomentumPressure
        variable = velocity
        pressure = p
        integrate_p_by_parts = true
        block = Fluid
    []
    [momentum_supg]
        type = INSADMomentumSUPG
        variable = velocity
        velocity = velocity
        block = Fluid
    []

    # Steady fluid energy equation
    [fluid_conduction]
        type = ADHeatConduction
        variable = T_f
        thermal_conductivity = k
        block = Fluid
    []
    [fluid_advection]
        type = INSADEnergyAdvection
        variable = T_f
        block = Fluid
    []
    [fluid_energy_supg]
        type = INSADEnergySUPG
        variable = T_f
        velocity = velocity
        block = Fluid
    []

    # In-plane conduction in the depth-averaged baseplate.
    [baseplate_conduction]
        type = ADHeatConduction
        variable = T_b
        thermal_conductivity = k_base_2d
        block = 'Fluid Solid'
    []

    # Chip heat enters the baseplate as a surface map. Dividing by d_ref
    # makes it a source consistent with the 2D equations per unit depth.
    [chip_heat]
        type = HeatSource
        variable = T_b
        function = chip_flux
        value = {{ q_chip_source_scale }}
        block = 'Fluid Solid'
    []

    # Equal-and-opposite heat exchange between baseplate and fluid under
    # open fluid areas. Reaction adds +h(T_b or T_f); CoupledForce subtracts
    # the other field.
    [floor_exchange_base_diagonal]
        type = ADReaction
        variable = T_b
        rate = {{ h_floor_over_depth }}
        block = Fluid
    []
    [floor_exchange_base_from_fluid]
        type = ADCoupledForce
        variable = T_b
        v = T_f
        coef = {{ h_floor_over_depth }}
        block = Fluid
    []
    [floor_exchange_fluid_diagonal]
        type = ADReaction
        variable = T_f
        rate = {{ h_floor_over_depth }}
        block = Fluid
    []
    [floor_exchange_fluid_from_base]
        type = ADCoupledForce
        variable = T_f
        v = T_b
        coef = {{ h_floor_over_depth }}
        block = Fluid
    []
[]

[InterfaceKernels]
    # Replace both fixed FinWalls temperature BCs with this conjugate
    # exchange. T_b supplies the fin-root/base temperature; fin efficiency
    # reduces the heat transfer to account for cooler fin tips.
    [fin_to_fluid_heat]
        type = ConjugateHeatTransfer
        variable = T_f
        T_fluid = T_f
        neighbor_var = T_b
        boundary = FinWalls
        htc = h_fin_effective
    []
[]

[BCs]
    [bottom_no_slip]
        type = ADVectorFunctionDirichletBC
        variable = velocity
        boundary = BottomWall
        function_x = 0
        function_y = 0
        set_z_comp = false
    []

    [fin_wall_no_slip]
        type = ADVectorFunctionDirichletBC
        variable = velocity
        boundary = FinWalls
        function_x = 0
        function_y = 0
        set_z_comp = false
    []

    [top_symmetry_normal]
        type = ADVectorFunctionDirichletBC
        variable = velocity
        boundary = Symmetry
        function_y = 0
        set_x_comp = false
        set_y_comp = true
        set_z_comp = false
    []

    [inlet_velocity]
        type = ADVectorFunctionDirichletBC
        variable = velocity
        boundary = Inlet
        function_x = inlet_function
        function_y = 0
        set_z_comp = false
    []

    # Simplified 2D outlet proxy on the vertical centerline. Pressure
    # is pinned here; no prescribed v is used for the out-of-plane port.
    [pressure_pin]
        type = DirichletBC
        variable = p
        boundary = Outlet
        value = {{ P_pin }}
    []

    [fluid_inlet_temperature]
        type = DirichletBC
        variable = T_f
        boundary = Inlet
        value = {{ T_in }}
    []
[]

[ICs]
    [velocity_ic]
        type = VectorFunctionIC
        variable = velocity
        function_x = inlet_function
        function_y = 0.0
        function_z = 0.0
    []
    [T_f_ic]
        type = ConstantIC
        variable = T_f
        value = {{ T_in }}
    []
    [T_b_ic]
        type = ConstantIC
        variable = T_b
        value = {{ T_in }}
    []
[]

[Materials]
    [fluid_properties]
        type = ADGenericConstantMaterial
        block = Fluid
        prop_names = 'rho mu k cp'
        prop_values = '${rho} ${mu} ${k} ${cp}'
    []
    [fluid_ins_stabilization]
        type = INSADStabilized3Eqn
        block = Fluid
        velocity = velocity
        pressure = p
        temperature = T_f
    []
    [baseplate_properties]
        type = ADGenericConstantMaterial
        block = 'Fluid Solid'
        prop_names = 'k_base_2d'
        prop_values = '{{k_base_2d }}'
    []
    [fin_heat_transfer]
        type = ADGenericConstantMaterial
        block = Fluid
        prop_names = 'h_fin_effective'
        prop_values = '{{ h_fin_effective }}'
    []
[]

[Functions]
    [inlet_function]
        type = ParsedFunction
        expression = '{{ inlet_expression }}'
    []
    [chip_flux]
        type = PiecewiseMulticonstant
        data_file = '{{ chip_power_map_file }}'
        direction = 'right right'
    []
[]

[Preconditioning]
    [SMP]
        type = SMP
        full = true
        solve_type = NEWTON
    []
[]

[Executioner]
    type = Steady
    solve_type = NEWTON
    automatic_scaling = true
    compute_scaling_once = false
    off_diagonals_in_auto_scaling = true
    resid_vs_jac_scaling_param = 0
    petsc_options_iname = '-pc_type -pc_factor_mat_solver_type'
    petsc_options_value = 'lu mumps'
    line_search = bt
    nl_rel_tol = 1e-8
    nl_abs_tol = 1e-12
    nl_max_its = 150
[]

[Debug]
    show_var_residual_norms = true
[]

[Outputs]
    exodus = true
    csv = true
[]