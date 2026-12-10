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
	int nb_wildbee_nests <- 20;

	/* Number of wildbees that live in (and start from) each wild bee nest */
	int nb_wildbees_per_nest <- 1;

	/* Number of honey bees that live in (and start from) the central hive */
	int nb_honeybees <- 20;

	/* ---------- Plant table (biodiversity scenario) ---------- */

	/* Plant table read from the CSV file; the first row is the header */
	file plants_csv <- csv_file("../includes/plants_biodiversity.csv", ",", true);

	/* Name of each plant species, by species id */
	map<int, string> species_name;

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
		rgb(255, 230, 125)	// 21 primrose: pale yellow
	];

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

	/* Initialisation: reads the plant table, creates the plant patches in the fields,
	   creates the honey bee hive in the centre with its honey bees, and the wild bee nests
	   at random locations with their wildbees; every bee starts at its home */
	init {
		do read_plant_table;
		do create_plant_patches;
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

	/* Action read_plant_table: stores name, nectar per cell and flowering period
	   of every species in the maps, using the id column as key */
	action read_plant_table {
		matrix data <- matrix(plants_csv);
		loop r from: 0 to: data.rows - 1 {
			int id <- int(data[0, r]);
			species_name[id] <- string(data[1, r]);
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

/* Species wildbee: a wild bee that moves randomly through the environment */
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

	/* Reflex move: during daytime the wildbee wanders randomly, turning by at most
	   +/- turn_amplitude / 2 degrees and moving speed * step = 360 m per step */
	reflex move when: is_daytime {
		do wander amplitude: turn_amplitude speed: speed;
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
	/* Output: the displays shown during the simulation */
	output {
		/* Display bee_display: shows the plant species, the hives and nests, and the bees;
		   the plant mesh is drawn first, then hive and nests, then the bee markers,
		   then the true-size bees, and the legend on top. The nectar field is not shown */
		display bee_display type: 3d {
			/* Plant species field as a flat map: each species id gets its flower colour
			   from species_colors (0 = no plant); the map does not change, so it is not redrawn */
			mesh plant_species color: palette(species_colors) scale: 0.0 refresh: false;
			species honeybee_hive aspect: base;
			species wildbee_nest aspect: base;
			species honeybee aspect: marker;
			species wildbee aspect: marker;
			species honeybee aspect: base;
			species wildbee aspect: base;

			/* Legend: current day, date, clock time and day phase, the hive, nest and bee
			   symbols, then one colour square and name per plant species */
			overlay position: {10 #px, 10 #px} size: {230 #px, 590 #px} background: #white transparency: 0.2 border: #black rounded: true {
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

				/* Plant species colours */
				loop k from: 0 to: length(species_colors) - 1 {
					float y <- 135 #px + k * 20 #px;
					draw square(12 #px) at: {18 #px, y} color: species_colors[k] border: #black;
					draw (k = 0 ? "no plant" : species_name[k]) at: {32 #px, y + 5 #px}
						color: #black font: font("Helvetica", 11, #plain);
				}
			}
		}
	}
}
