/**
* Name: Bee
* A bee environment in which wildbees move randomly.
* Author: TheresaWein
* Tags: bee, wildbee, random movement
*/

model Bee

/* Global species: defines the environment (world) and creates the initial agents */
global {
	/* Size of the environment: a square of 2 km x 2 km */
	geometry shape <- square(2 #km);

	/* Duration of one simulation step: 1 second */
	float step <- 1 #s;

	/* Number of wildbees created at the start of the simulation */
	int nb_wildbees <- 20;

	/* Initialisation: creates the wildbees at random locations in the environment */
	init {
		create wildbee number: nb_wildbees;
	}
}

/* Species wildbee: a wild bee that moves randomly through the environment */
species wildbee skills: [moving] {
	/* Body length of the wildbee (long axis of the ellipse) */
	float body_length <- 15 #mm;

	/* Body width of the wildbee (short axis of the ellipse) */
	float body_width <- 7 #mm;

	/* Movement speed of the wildbee (attribute of the moving skill) */
	float speed <- 4 #m / #s;

	/* Maximum change of heading per step for the random movement, in degrees */
	float turn_amplitude <- 120.0;

	/* Diameter of the display marker; only for visibility at full zoom,
	   it has no effect on the simulation */
	float marker_size <- 20 #m;

	/* Reflex move: every step the wildbee wanders randomly, turning by at most
	   +/- turn_amplitude / 2 degrees and moving speed * step = 4 m */
	reflex move {
		do wander amplitude: turn_amplitude speed: speed;
	}

	/* Aspect base: black ellipse with a yellow outline, rotated to the heading */
	aspect base {
		draw ellipse(body_length, body_width) color: #black border: #yellow rotate: heading;
	}

	/* Aspect marker: yellow circle with a black outline, marker_size wide,
	   so the wildbee stays visible when the whole environment is shown */
	aspect marker {
		draw circle(marker_size / 2) color: #yellow border: #black;
	}
}

/* Experiment bee_environment: runs the simulation with a graphical display */
experiment bee_environment type: gui {
	/* Output: the displays shown during the simulation */
	output {
		/* Display bee_display: shows the wildbees in the environment;
		   the marker layer is drawn first, the true-size bee on top of it */
		display bee_display {
			species wildbee aspect: marker;
			species wildbee aspect: base;
		}
	}
}
