# Vehicle physics

Northline Rally uses one `RigidBody3D` controller ([rally_car.gd](../scripts/rally_car.gd)) and one independent configuration per vehicle. Godot integrates the chassis at 60 Hz. Each wheel casts a suspension ray against the collision surface, calculates its spring and damper load, and applies longitudinal and lateral tire forces at its own contact patch. Wheel angular velocity and steering geometry drive the visible wheel pivots. The engine uses a torque curve, gear ratios, simplified clutch and shift timing, drivetrain distribution, and engine braking. Service braking has slip-limited ABS behavior, while the handbrake can lock the rear wheels. Ramps launch the car through terrain geometry and gravity.

## Northline R04

The [Northline R04 specification](../assets/vehicles/specs/northline_r04.tres) uses 1,340 kg, a 2.479 m wheelbase, a 1.506/1.504 m front/rear track, 205/45 R16 tire dimensions, 47/53 front/rear torque distribution, five forward ratios and a 3.111 final drive. The torque curve is an approximation of the published 1993 Lancia Delta HF Integrale Evo 2 engine data (308 Nm CEE at 2,500 rpm and 155 kW CEE at 5,750 rpm). Static mass distribution (approximately 63.7% front) follows an independently weighed Evo 2.

Sources:

- [Lancia 1993 factory technical supplement](https://berlinasportivo.com/Technical/lancia/hfintevo2/introduction.pdf)
- [Factory 1991 gearbox and differential data](https://www.avtoitalia.ru/katalog/Lancia%20delta/Vol%202/08%20-%20Evo%201%20Technical%20Data.pdf#page=31)
- [Factory 1991 front suspension data](https://www.avtoitalia.ru/katalog/Lancia%20delta/Vol%202/08%20-%20Evo%201%20Technical%20Data.pdf#page=45) and [rear suspension data](https://www.avtoitalia.ru/katalog/Lancia%20delta/Vol%202/08%20-%20Evo%201%20Technical%20Data.pdf#page=47). These give approximate spring rates of 19.9 and 21.3 kN/m for the preceding Evo 1 and serve as a starting point for the Evo 2.
- [Auto Motor und Sport Evo 2 test](https://www.auto-motor-und-sport.de/test/lancia-delta-integrale-evo-2/) for the measured axle weights and braking deceleration.

The inertia tensor, center-of-mass height, damper coefficients, tire grip, effective rolling resistance and detailed torque response are calibration estimates. The gravel setup models a road-based all-wheel-drive hatchback prepared for rally stages. The factory asphalt performance is a reference for verification. The fictional [Northline Coupé](../assets/vehicles/specs/northline_coupe.tres) has its own lighter chassis, six-speed gearbox and rear-wheel drive.

## Group A competition cars

The [Northline S03](../assets/vehicles/specs/northline_s03.tres) draws on the 1999 Mitsubishi Lancer Evolution VI, which used a two-litre turbo engine and remained in Group A. Mitsubishi lists 4.35 m overall length, 1.77 m width, 290 PS and around 510 Nm of peak engine torque for that season. The game uses a 1,230 kg competition chassis, a six-speed gearbox and 51/49 front/rear torque distribution. The engine model has its strongest torque in the middle of the rev range. See the [Mitsubishi Motors WRC archive](https://www.mitsubishi-motors.com/en/brand/motorsports/wrc/1999/) and [FIA homologation A-5585](https://historicdb.fia.com/car/mitsubishi-lancer-evolution-cp9a-1998).

The [Northline H05](../assets/vehicles/specs/northline_h05.tres) draws on the Ford Escort RS Cosworth. Its seven ratios follow the competition MS90 gearbox documented in Ford Motorsport's Group A workshop guide. The game uses a 1,240 kg chassis, a 2.55 m wheelbase, a rear-biased 45/55 torque split and an estimated combined final-drive reduction that suits the competition gearset. The engine develops maximum torque around 4,200 rpm with a slower turbo response and closely spaced upper gears. See the [Ford Motorsport Group A manual](https://www.valvers.com/dl/engineering/cossiebuild_gpa_complete.pdf) and [FIA homologation records](https://historicdb.fia.com/car/ford-escort-rs-cosworth).

The detailed torque curves, inertia tensors, axle weight and torque distributions, gear reductions, tire grip and suspension settings are simulation estimates. The H05's individual forward ratios use the published MS90 figures. The following results were measured by the game's fixed-step test on a level surface.

| Vehicle | Asphalt 0–100 km/h | Asphalt 100–0 km/h | Gravel 0–50 km/h |
| --- | ---: | ---: | ---: |
| Northline S03 | 4.00 s | 34.5 m | 1.80 s |
| Northline H05 | 4.18 s | 35.2 m | 1.87 s |

## Adding a car

1. Create a new `.tres` resource with the [vehicle specification script](../scripts/vehicles/vehicle_spec.gd) and fill in its mass, dimensions, suspension, tires, transmission, engine, braking and steering characteristics. Copy an existing resource as a starting point and change the values for the new car.
2. Assign a new integer `id`, a display name, and a model script extending [CarModel](../scripts/rally_car_model.gd). The model root represents the nominal road plane, with forward along negative Z. Provide four wheel pivots in front-left, front-right, rear-left, rear-right order, and two front steering pivots. The base model aligns them with the configured tracks, wheelbase and radius.
3. Add the resource to `SPECS` in the [vehicle catalog](../scripts/vehicles/vehicle_catalog.gd). Keep the existing IDs stable, because recorded ghosts refer to them.
4. Run the vehicle physics test and the stage drive tests. The vehicle menu and ghost renderer use the catalog. Each vehicle gets a fresh specification instance and wheel/transmission state when selected.

All lengths, loads and performance data in the specifications use SI units except the engine RPM and dimensionless ratios. Surface grip and rolling resistance are indexed in the order gravel, grass, water and asphalt.

```sh
godot --headless --path . --fixed-fps 60 --script res://tests/vehicle_physics.gd
godot --headless --path . --fixed-fps 60 --script res://tests/classic_vehicle_physics.gd
godot --headless --path . --fixed-fps 60 --script res://tests/smoke.gd
godot --headless --path . --fixed-fps 60 --script res://tests/stages.gd
```
