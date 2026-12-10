/**
* Name: Bee
* A bee environment in which wildbees move randomly.
* Author: TheresaWein
* Tags: bee, wildbee, random movement
*/

model Bee

/* Global species: defines the environment (world) and creates the initial agents */
global {
	/* Size of the environment: a square of 4000 m x 4000 m */
	geometry shape <- square(4000 #m);

	/* Duration of one simulation step (cycle): 1 minute */
	float step <- 1 #minute;

	/* Calendar date and time of the simulation start: 20 April, 06:00 (sunrise);
	   used for the date and clock in the legend */
	date starting_date <- date([2025, 4, 20, 6, 0, 0]);

	/* Current simulation day: day 1 = 20 April, increases by 1 at every midnight;
	   the 6 h are added because the simulation starts at 06:00 */
	int current_day <- 1 update: int((time + 6 #h) / #day) + 1;

	/* Daytime flag: true from 06:00 to 17:59, false at night (18:00 to 05:59) */
	bool is_daytime <- true update: current_date.hour >= 6 and current_date.hour < 18;

	/* Number of wild bee nests, placed at random locations in the landscape */
	int nb_wildbee_nests <- 885;

	/* Number of wildbees that live in (and start from) each wild bee nest */
	int nb_wildbees_per_nest <- 1;

	/* Number of honey bees that live in (and start from) the central hive */
	int nb_honeybees <- 2000;

	/* ---------- Scenario ---------- */

	/* Landscape scenario: "biodiversity" (random patches of 21 species) or
	   "agriculture" (rape fields with flower strips); chosen as experiment parameter */
	string scenario <- "biodiversity" among: ["biodiversity", "agriculture"];

	/* ---------- Plant table (file depends on the scenario) ---------- */

	/* Name of each plant species, by species id */
	map<int, string> species_name;

	/* Type of each plant species (e.g. flower, fruit tree, monoculture), by species id */
	map<int, string> species_type;

	/* Nectar per cell of each plant species in mL, by species id */
	map<int, float> species_nectar;

	/* First flowering day of each plant species (day 1 = 20 April), by species id */
	map<int, int> species_start_day;

	/* Last flowering day of each plant species (day 1 = 20 April), by species id */
	map<int, int> species_end_day;

	/* Display colour of each plant species, indexed by species id (position 0 = no plant).
	   The colours follow the real flower colour of each species; similar colours are shaded
	   so they stay distinguishable. The order must match the id column of the plant table */
	list<rgb> species_colors <- [
		rgb(150, 215, 110),	// 0  no plant: bright meadow green
		rgb(250, 205, 20),	// 1  dandelion: bright yellow
		rgb(195, 150, 205),	// 2  thyme: light purple
		rgb(250, 210, 220),	// 3  apple tree: white-pink
		rgb(255, 180, 200),	// 4  cherry tree: pink
		rgb(60, 105, 225),	// 5  cornflower: blue
		rgb(215, 70, 95),	// 6  raspberry shrub: light red
		rgb(175, 125, 225),	// 7  lilac: lilac
		rgb(240, 232, 190),	// 8  elderberry tree: cream
		rgb(255, 255, 255),	// 9  daisy: white
		rgb(225, 25, 25),	// 10 poppy: red
		rgb(240, 115, 165),	// 11 rose bush: pink
		rgb(230, 240, 225),	// 12 pear tree: greenish white
		rgb(250, 150, 170),	// 13 peach tree: salmon pink
		rgb(65, 140, 55),	// 14 basil: green
		rgb(250, 245, 165),	// 15 chamomile: white-yellow
		rgb(215, 195, 80),	// 16 sweet clove: ochre yellow
		rgb(195, 95, 130),	// 17 cranberry shrub: dark pink
		rgb(85, 65, 180),	// 18 hyazinth: blue-violet
		rgb(130, 85, 190),	// 19 lavender: purple
		rgb(195, 35, 120),	// 20 bee balm: magenta
		rgb(255, 230, 125),	// 21 primrose: pale yellow
		rgb(240, 235, 40)	// 22 rape: lemon yellow (agriculture monoculture)
	];

	/* Colours used for the plant map: the part of species_colors from the lowest to the
	   highest species id present in the field, because the palette is spread over the
	   field's value range (set after the landscape is built) */
	list<rgb> map_colors;

	/* Species ids shown in the legend: 0 (no plant) only if such cells exist,
	   then all species of the plant table in id order (set after the landscape is built) */
	list<int> legend_ids;

	/* ---------- Landscape fields ---------- */

	/* Number of field cells per side: 800 cells x 5 m = 4000 m */
	int nb_cells <- 800;

	/* Side length of one field cell: 5 m */
	float cell_size <- 5 #m;

	/* Plant species of each cell: the species id from the table (0 = no plant) */
	field plant_species <- field(nb_cells, nb_cells, 0.0);

	/* Maximum nectar of each cell in mL (nectar_per_cell_mL of its species) */
	field max_nectar <- field(nb_cells, nb_cells, 0.0);

	/* Current nectar of each cell in mL */
	field nectar <- field(nb_cells, nb_cells, 0.0);

	/* ---------- Random plant patches ---------- */

	/* Number of circular plant patches placed at random in the landscape */
	int nb_patches <- 3000;

	/* Smallest patch radius */
	float patch_radius_min <- 10 #m;

	/* Largest patch radius */
	float patch_radius_max <- 50 #m;

	/* ---------- Agricultural landscape (agriculture scenario) ---------- */

	/* Side length of one square rape field: 500 m (8 x 8 = 64 fields) */
	float rape_field_size <- 500 #m;

	/* Strip width (in cells) used for the first build: 5 cells = 25 m */
	int strip_width_start <- 5;

	/* Target share of flower strip cells in the total area: 10 % */
	float strip_share_target <- 0.10;

	/* Accepted deviation from the target share: +/- 0.5 % (9.5 % to 10.5 %) */
	float strip_share_tolerance <- 0.005;

	/* Strip width (in cells) actually used after the share check */
	int strip_width;

	/* Actual share of flower strip cells in the total area after the share check */
	float strip_share;

	/* Initialisation: reads the plant table of the scenario, builds the landscape of the
	   scenario, prepares the map colours and legend, creates the honey bee hive in the
	   centre with its honey bees, and the wild bee nests at random locations with their
	   wildbees; every bee starts at its home */
	init {
		do read_plant_table;
		if (scenario = "biodiversity") {
			do create_plant_patches;
		} else {
			do create_agricultural_landscape;
		}
		do prepare_map_legend;
		create honeybee_hive {
			location <- world.location;
			create honeybee number: nb_honeybees {
				home <- myself;
				location <- myself.location;
			}
		}
		create wildbee_nest number: nb_wildbee_nests {
			create wildbee number: nb_wildbees_per_nest {
				home <- myself;
				location <- myself.location;
			}
		}
	}

	/* Action read_plant_table: reads plants_<scenario>.csv (first row = header) and stores
	   name, type, nectar per cell and flowering period of every species in the maps,
	   using the id column as key */
	action read_plant_table {
		matrix data <- matrix(csv_file("../includes/plants_" + scenario + ".csv", ",", true));
		loop r from: 0 to: data.rows - 1 {
			int id <- int(data[0, r]);
			species_name[id] <- string(data[1, r]);
			species_type[id] <- string(data[2, r]);
			species_nectar[id] <- float(data[6, r]);
			species_start_day[id] <- int(data[7, r]);
			species_end_day[id] <- int(data[8, r]);
		}
	}

	/* Action create_plant_patches: places nb_patches circular patches with a random
	   centre, a random radius and a random species; every cell inside a patch gets the
	   species id, its maximum nectar, and its nectar set to the maximum (as in the UML).
	   Later patches overwrite earlier ones; cells outside all patches stay 0 (no plant) */
	action create_plant_patches {
		list<int> ids <- species_name.keys;
		loop times: nb_patches {
			int sp <- one_of(ids);
			float r <- rnd(patch_radius_min, patch_radius_max) / cell_size;
			int cx <- rnd(nb_cells - 1);
			int cy <- rnd(nb_cells - 1);
			loop i from: max(0, cx - int(r)) to: min(nb_cells - 1, cx + int(r)) {
				loop j from: max(0, cy - int(r)) to: min(nb_cells - 1, cy + int(r)) {
					if ((i - cx) ^ 2 + (j - cy) ^ 2 <= r ^ 2) {
						plant_species[i, j] <- float(sp);
						max_nectar[i, j] <- species_nectar[sp];
						nectar[i, j] <- species_nectar[sp];
					}
				}
			}
		}
	}

	/* Action create_agricultural_landscape: divides the world into square rape fields of
	   rape_field_size; all cells get the monoculture species (rape), except a flower strip
	   along the northern (top) and western (left) edge of every field. Strip cells are
	   filled in 2 x 2-cell patches, each patch with one random strip species (equal
	   probability), so the strips form a mosaic. After building, the share of strip cells
	   is computed and printed; if it is not within target +/- tolerance, the strip width
	   is changed by 1 cell and the landscape is rebuilt (at most 20 attempts) */
	action create_agricultural_landscape {
		int rape_id <- first(species_type.keys where (species_type[each] = "monoculture"));
		list<int> strip_ids <- species_type.keys where (species_type[each] != "monoculture");
		int cells_per_field <- int(rape_field_size / cell_size);
		int nb_blocks <- (nb_cells + 1) div 2;
		int w <- strip_width_start;
		int attempt <- 0;
		bool accepted <- false;
		loop while: !accepted and attempt < 20 {
			attempt <- attempt + 1;

			/* One random strip species per 2 x 2-cell patch */
			matrix<int> block_species <- matrix_with({nb_blocks, nb_blocks}, 0);
			loop bi from: 0 to: nb_blocks - 1 {
				loop bj from: 0 to: nb_blocks - 1 {
					block_species[bi, bj] <- one_of(strip_ids);
				}
			}

			/* Fill the cells: strip species near the northern / western field edge, rape elsewhere */
			int nb_strip_cells <- 0;
			loop i from: 0 to: nb_cells - 1 {
				loop j from: 0 to: nb_cells - 1 {
					int sp <- rape_id;
					if ((i mod cells_per_field) < w or (j mod cells_per_field) < w) {
						sp <- block_species[i div 2, j div 2];
						nb_strip_cells <- nb_strip_cells + 1;
					}
					plant_species[i, j] <- float(sp);
					max_nectar[i, j] <- species_nectar[sp];
					nectar[i, j] <- species_nectar[sp];
				}
			}

			/* Share check: accept, or adjust the strip width and rebuild */
			strip_share <- nb_strip_cells / (nb_cells * nb_cells);
			write "Attempt " + attempt + ": strip width " + w + " cells (" + (w * cell_size) + " m), strip share "
				+ (round(strip_share * 10000) / 100) + " %";
			if (abs(strip_share - strip_share_target) <= strip_share_tolerance) {
				accepted <- true;
			} else {
				w <- strip_share < strip_share_target ? w + 1 : max(1, w - 1);
			}
		}
		strip_width <- w;
		if (!accepted) {
			write "Strip share not within the accepted range after 20 attempts";
		}
	}

	/* Action prepare_map_legend: takes the part of species_colors from the lowest to the
	   highest species id present in the field as map colours, and lists the legend ids
	   (0 = no plant only if such cells exist, then the species of the plant table) */
	action prepare_map_legend {
		int min_id <- int(min(plant_species));
		int max_id <- int(max(plant_species));
		map_colors <- copy_between(species_colors, min_id, max_id + 1);
		legend_ids <- (min_id = 0 ? [0] : []) + (species_name.keys sort_by each);
	}

	/* Function is_flowering: true if the species flowers on the current simulation day
	   (flowering_start_day <= current_day <= flowering_end_day); false for 0 (no plant) */
	bool is_flowering (int sp) {
		if (sp = 0) { return false; }
		return current_day >= species_start_day[sp] and current_day <= species_end_day[sp];
	}

	/* Reflex skip_night: at night, as soon as every honey bee and wildbee is back home,
	   the step is set to the time left until 06:00, so the rest of the night passes
	   in one single cycle */
	reflex skip_night when: !is_daytime
			and honeybee all_match (each.location = each.home.location)
			and wildbee all_match (each.location = each.home.location) {
		float seconds_of_day <- current_date.hour * 3600.0 + current_date.minute * 60.0 + current_date.second;
		step <- (current_date.hour >= 18 ? 30 #h : 6 #h) - seconds_of_day;
	}

	/* Reflex reset_step: at 06:00, after a skipped night, the step is set back to 1 minute */
	reflex reset_step when: is_daytime and step != 1 #minute {
		step <- 1 #minute;
	}
}

/* Species honeybee_hive: the hive of the honey bee colony, placed in the centre of the landscape */
species honeybee_hive {
	/* Display size of the hive symbol; only for visibility, no effect on the simulation */
	float symbol_size <- 60 #m;

	/* Aspect base: orange-brown square with a black outline */
	aspect base {
		draw square(symbol_size) color: rgb(205, 120, 30) border: #black;
	}
}

/* Species wildbee_nest: the nest of wild bees, placed at a random location in the landscape */
species wildbee_nest {
	/* Display size of the nest symbol; only for visibility, no effect on the simulation */
	float symbol_size <- 40 #m;

	/* Total nectar delivered to this nest by its wildbees, in µL */
	float stored_nectar <- 0.0;

	/* Aspect base: dark brown triangle with a black outline */
	aspect base {
		draw triangle(symbol_size) color: rgb(100, 60, 30) border: #black;
	}
}

/* Species honeybee: a honey bee that, for now, moves randomly through the environment */
species honeybee skills: [moving] {
	/* Hive the honey bee lives in and starts from */
	honeybee_hive home;

	/* Body length of the honey bee (long axis of the ellipse) */
	float body_length <- 15 #mm;

	/* Body width of the honey bee (short axis of the ellipse) */
	float body_width <- 7 #mm;

	/* Movement speed of the honey bee (attribute of the moving skill) */
	float speed <- 4 #m / #s;

	/* Maximum change of heading per step for the random movement, in degrees */
	float turn_amplitude <- 120.0;

	/* Diameter of the display marker; only for visibility at full zoom,
	   it has no effect on the simulation */
	float marker_size <- 20 #m;

	/* Reflex move: during daytime the honey bee wanders randomly, turning by at most
	   +/- turn_amplitude / 2 degrees and moving speed * step = 240 m per step */
	reflex move when: is_daytime {
		do wander amplitude: turn_amplitude speed: speed;
	}

	/* Reflex go_home: at night the honey bee flies straight back to its hive
	   (at most speed * step = 240 m per step) and rests there until 06:00 */
	reflex go_home when: !is_daytime and location != home.location {
		do goto target: home.location speed: speed;
	}

	/* Aspect base: yellow ellipse with a black outline, rotated to the heading */
	aspect base {
		draw ellipse(body_length, body_width) color: #yellow border: #black rotate: heading;
	}

	/* Aspect marker: yellow circle with a black outline, marker_size wide,
	   so the honey bee stays visible when the whole environment is shown */
	aspect marker {
		draw circle(marker_size / 2) color: #yellow border: #black;
	}
}

/* Species wildbee: a wild bee that, during daytime, searches for flowering plants within its
   perception radius, collects nectar until its load is full, brings it to its nest and rests
   there for a short time; it does not remember flowers and searches again every cycle */
species wildbee skills: [moving] {
	/* Nest the wildbee lives in and starts from */
	wildbee_nest home;

	/* Body length of the wildbee (long axis of the ellipse) */
	float body_length <- 15 #mm;

	/* Body width of the wildbee (short axis of the ellipse) */
	float body_width <- 7 #mm;

	/* Movement speed of the wildbee (attribute of the moving skill) */
	float speed <- 6 #m / #s;

	/* Maximum change of heading per step for the random movement, in degrees */
	float turn_amplitude <- 120.0;

	/* Diameter of the display marker; only for visibility at full zoom,
	   it has no effect on the simulation */
	float marker_size <- 20 #m;

	/* Radius within which the wildbee perceives flowering plants: 20 m (4 cells) */
	float perception_radius <- 20 #m;

	/* Maximum distance from its nest in which the wildbee forages */
	float foraging_distance <- 300 #m;

	/* Maximum amount of nectar the wildbee can carry, in µL */
	float load_capacity <- 20.0;

	/* Amount of nectar collected from one flower, in µL */
	float nectar_per_flower <- 1.0;

	/* Number of flowers the wildbee visits per cycle (1 min) on a flowering cell */
	int flowers_per_cycle <- 10;

	/* Time the wildbee rests in its nest after unloading */
	float rest_duration <- 2 #minute;

	/* Nectar the wildbee currently carries, in µL */
	float load <- 0.0;

	/* Number of cycles the wildbee still rests in its nest */
	int rest_left <- 0;

	/* Reflex daily_activity: during daytime, the wildbee either rests in its nest,
	   flies home with a full load, or forages (searches, flies to a flower, collects) */
	reflex daily_activity when: is_daytime {
		if (rest_left > 0) {
			rest_left <- rest_left - 1;
		} else if (load >= load_capacity) {
			do return_home;
		} else {
			do forage;
		}
	}

	/* Action return_home: flies straight to the nest (at most speed * step = 360 m per step);
	   on arrival, adds the load to the nest's stored nectar, empties the load and starts
	   resting for rest_duration */
	action return_home {
		do goto target: home.location speed: speed;
		if (location = home.location) {
			home.stored_nectar <- home.stored_nectar + load;
			load <- 0.0;
			rest_left <- int(rest_duration / step);
		}
	}

	/* Action forage: searches for the nearest suitable flower cell; if one is found, the
	   wildbee flies to it and collects nectar in the same cycle; otherwise it wanders
	   randomly (speed * step = 360 m) and is kept within its foraging distance */
	action forage {
		point flower <- find_flower();
		if (flower != nil) {
			do goto target: flower speed: speed;
			do collect_nectar;
		} else {
			do wander amplitude: turn_amplitude speed: speed;
			do stay_in_range;
		}
	}

	/* Function find_flower: returns the centre of the nearest cell within the perception
	   radius that lies within the foraging distance of the nest, has a plant that flowers
	   today and holds at least the nectar of one flower; nil if there is none */
	point find_flower {
		int ci <- min(nb_cells - 1, int(location.x / cell_size));
		int cj <- min(nb_cells - 1, int(location.y / cell_size));
		int r <- int(perception_radius / cell_size);
		point best <- nil;
		float best_dist <- #infinity;
		loop i from: max(0, ci - r) to: min(nb_cells - 1, ci + r) {
			loop j from: max(0, cj - r) to: min(nb_cells - 1, cj + r) {
				point c <- {(i + 0.5) * cell_size, (j + 0.5) * cell_size};
				float d <- location distance_to c;
				if (d <= perception_radius and d < best_dist and (home.location distance_to c) <= foraging_distance) {
					int sp <- int(plant_species[i, j]);
					if (sp > 0 and nectar[i, j] >= nectar_per_flower / 1000.0 and world.is_flowering(sp)) {
						best <- c;
						best_dist <- d;
					}
				}
			}
		}
		return best;
	}

	/* Action collect_nectar: visits up to flowers_per_cycle flowers on the current cell,
	   limited by the free load capacity and the nectar in the cell; each flower gives
	   nectar_per_flower µL, which is removed from the nectar field (field unit: mL) */
	action collect_nectar {
		int i <- min(nb_cells - 1, int(location.x / cell_size));
		int j <- min(nb_cells - 1, int(location.y / cell_size));
		int free_flowers <- int(floor((load_capacity - load) / nectar_per_flower + 0.000001));
		int cell_flowers <- int(floor(nectar[i, j] * 1000.0 / nectar_per_flower + 0.000001));
		int nb_flowers <- min([flowers_per_cycle, free_flowers, cell_flowers]);
		float amount <- nb_flowers * nectar_per_flower;
		load <- load + amount;
		nectar[i, j] <- max(0.0, nectar[i, j] - amount / 1000.0);
	}

	/* Action stay_in_range: if the wildbee is farther than foraging_distance from its nest,
	   it is placed on the foraging circle around the nest and turned towards the nest */
	action stay_in_range {
		float d <- location distance_to home.location;
		if (d > foraging_distance) {
			location <- home.location + (location - home.location) * (foraging_distance / d);
			heading <- location towards home.location;
		}
	}

	/* Reflex go_home: at night the wildbee flies straight back to its nest
	   (at most speed * step = 360 m per step) and rests there until 06:00 */
	reflex go_home when: !is_daytime and location != home.location {
		do goto target: home.location speed: speed;
	}

	/* Aspect base: black ellipse with a yellow outline, rotated to the heading */
	aspect base {
		draw ellipse(body_length, body_width) color: #black border: #yellow rotate: heading;
	}

	/* Aspect marker: black circle with a white outline, marker_size wide,
	   so the wildbee stays visible when the whole environment is shown */
	aspect marker {
		draw circle(marker_size / 2) color: #black border: #white;
	}
}

/* Experiment bee_environment: runs the simulation with a graphical display */
experiment bee_environment type: gui {
	/* Parameter scenario: chooses the landscape (biodiversity or agriculture) */
	parameter "Scenario" var: scenario;

	/* Output: the displays shown during the simulation */
	output {
		/* Display bee_display: shows the plant species, the hives and nests, and the bees;
		   the plant mesh is drawn first, then hive and nests, then the bee markers,
		   then the true-size bees, and the legend on top. The nectar field is not shown */
		display bee_display type: 3d {
			/* Plant species field as a flat map: each species id gets its flower colour
			   from map_colors (0 = no plant); the map does not change, so it is not redrawn */
			mesh plant_species color: palette(map_colors) scale: 0.0 refresh: false;
			species honeybee_hive aspect: base;
			species wildbee_nest aspect: base;
			species honeybee aspect: marker;
			species wildbee aspect: marker;
			species honeybee aspect: base;
			species wildbee aspect: base;

			/* Legend: current day, date, clock time and day phase, the hive, nest and bee
			   symbols, then one colour square and name per plant species of the scenario;
			   the height adapts to the number of legend entries */
			overlay position: {10 #px, 10 #px} size: {230 #px, (145 + length(legend_ids) * 20) #px} background: #white transparency: 0.2 border: #black rounded: true {
				draw "Day " + current_day + " (" + current_date.day + "." + current_date.month + ".) "
					+ string(current_date, "HH:mm") + " - " + (is_daytime ? "day" : "night")
					at: {10 #px, 20 #px} color: #black font: font("Helvetica", 12, #bold);

				/* Hive, nest and bee symbols */
				draw square(12 #px) at: {18 #px, 45 #px} color: rgb(205, 120, 30) border: #black;
				draw "honey bee hive" at: {32 #px, 50 #px} color: #black font: font("Helvetica", 11, #plain);
				draw triangle(12 #px) at: {18 #px, 65 #px} color: rgb(100, 60, 30) border: #black;
				draw "wild bee nest" at: {32 #px, 70 #px} color: #black font: font("Helvetica", 11, #plain);
				draw circle(6 #px) at: {18 #px, 85 #px} color: #yellow border: #black;
				draw "honey bee" at: {32 #px, 90 #px} color: #black font: font("Helvetica", 11, #plain);
				draw circle(6 #px) at: {18 #px, 105 #px} color: #black border: #white;
				draw "wild bee" at: {32 #px, 110 #px} color: #black font: font("Helvetica", 11, #plain);

				/* Plant species colours of the active scenario */
				loop k from: 0 to: length(legend_ids) - 1 {
					int id <- legend_ids[k];
					float y <- 135 #px + k * 20 #px;
					draw square(12 #px) at: {18 #px, y} color: species_colors[id] border: #black;
					draw (id = 0 ? "no plant" : species_name[id]) at: {32 #px, y + 5 #px}
						color: #black font: font("Helvetica", 11, #plain);
				}
			}
		}
	}
}
