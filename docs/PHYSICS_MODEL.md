# CannonSiege Physics & Structural Mechanics Model

This document explains the real-world physics equations implemented in **CannonSiege** so students, educators, and contributors can trace every visual overlay back to the source code.

## 1. Projectile Ballistics & Aerodynamics (`BallisticsCalculator.swift`)

Every airborne cannonball experiences gravity and quadratic aerodynamic drag relative to the 3D wind vector:

$$\vec{v}_{\text{rel}} = \vec{v} - \vec{v}_{\text{wind}}$$

$$\vec{F}_d = -\frac{1}{2} \rho_{\text{air}} C_d A \|\vec{v}_{\text{rel}}\| \vec{v}_{\text{rel}}$$

$$\vec{a} = \begin{pmatrix} 0 \\ -g \\ 0 \end{pmatrix} + \frac{\vec{F}_d}{m}$$

- $\rho_{\text{air}} = 1.225\text{ kg/m}^3$ (sea-level standard atmosphere)
- $g = 9.81\text{ m/s}^2$
- $A = \pi r^2$ (sphere cross-sectional area)
- The aiming preview integrates this ODE with **4th-order Runge-Kutta (RK4)** and plots both the real drag+wind trajectory (cyan) and an ideal vacuum parabola (faint white) side by side.

### Ammunition Comparison

| Cannonball | Mass $m$ | Radius $r$ | Drag $C_d$ | Restitution $e$ | Educational Takeaway |
| --- | --- | --- | --- | --- | --- |
| Cast Iron Shot | 48 kg | 0.30 m | 0.47 | 0.24 | Balanced momentum and drag |
| Heavy Granite | 75 kg | 0.38 m | 0.54 | 0.14 | Large impulse & crushing contact |
| Dense Steel | 62 kg | 0.31 m | 0.44 | 0.34 | Highest kinetic energy retention |
| Light Hollow | 14 kg | 0.32 m | 0.50 | 0.42 | Strongly deflected by air drag & crosswind |

## 2. Rigid-Body Dynamics & Mass Scaling (`StructureBuilder.swift`)

SceneKit's Bullet physics world runs at **120 Hz** (`timeStep = 1/120 s`). All simulation masses are scaled uniformly by $k = 0.01$ (`100 kg -> 1.0` Bullet unit):

- Gravitational acceleration $g$ is mass-independent.
- Momentum conservation $m_1 v_1 + m_2 v_2$ and Coulomb friction $F_f = \mu N$ scale linearly with $k$, leaving all velocities and trajectories identical while keeping tall masonry stacks and multi-link chain joints numerically stable.
- When `SCNPhysicsContactDelegate` reports `contact.collisionImpulse`, the engine divides by $k$ to recover true SI impulse $J$ in $\text{N}\cdot\text{s}$.

## 3. Stress, Strain & Failure (`StructuralPhysicsEngine.swift`)

For each masonry or timber block:

1. **Static Overburden Compressive Stress**:
   $$\sigma_{\text{static}} = \frac{F_N}{A_{\text{bearing}}}$$
   computed top-down by summing each block's weight plus the load transferred from supported blocks above it.

2. **Dynamic Impact Stress**:
   $$F_{\text{peak}} = \frac{J}{\Delta t_{\text{contact}}}, \qquad \sigma_{\text{impact}} = \frac{F_{\text{peak}}}{A_{\text{contact}}}$$
   where $\Delta t_{\text{contact}}$ reflects material stiffness (e.g. `0.006 s` for cast iron vs `0.022 s` for oak timber).

3. **Shear Stress & Von Mises Equivalent Stress**:
   $$\sigma_v = \sqrt{(\sigma_{\text{static}} + \sigma_{\text{impact}})^2 + 3\tau^2}$$

4. **Hooke's Law Elastic Strain** (reported in microstrain $\mu\varepsilon = \varepsilon \times 10^6$):
   $$\varepsilon = \frac{\sigma_v}{E}$$
   Because oak timber ($E = 11.5\text{ GPa}$) is much more compliant than granite ($E = 52.0\text{ GPa}$), switching to **Strain ($\varepsilon$)** mode visibly reveals why timber beams deform far more than stone piers under identical stress.

5. **Safety Factor**:
   $$SF = \frac{\sigma_{\text{ult}}}{\sigma_v}$$

## 4. Articulated Chains & Pendulum Tension (`StructureBuilder.swift`)

Suspended blocks hang from chains of discrete rigid links joined end-to-end with `SCNPhysicsBallSocketJoint`. While swinging at speed $v$ on a chain of effective length $L$, the live chain tension is modeled as:

$$T = m\left(g + \frac{v^2}{L}\right)$$

which spikes visibly in purple/orange/red on the heatmap and 3D vector overlay whenever a cannonball sets a hanging block or portcullis rocking.
