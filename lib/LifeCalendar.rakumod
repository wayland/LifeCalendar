use v6.d;

use Cairo;

use	LCDate;

class	KeyItem {
	has	Str	$.slug is built;
	has	Str	$.description is built;

	has	Num	@!fill   = @((1e0, 1e0, 1e0));
	has	Num	@!border = @((0e0, 0e0, 0e0));
	has		$!context is built;

	has Int $!box-line-width = 3;

	submethod TWEAK(
		:@fill,
		:@border,
	) {
		@fill and @!fill = @fill;
		@border and @!border = @border;
	}

	=begin pod
	=head3 method draw-square

		method draw-square(Num $pos-x, Num $pos-y, $box-size, :@fillcolour)

		Draws a square at pos_x,pos_y

	=end pod

	method draw-square(Num $pos-x, Num $pos-y, $box-size, @border) {
		$!context.line_width = $!box-line-width;
		$!context.rgb(|@border);
		$!context.move_to($pos-x, $pos-y);

		$!context.rectangle($pos-x, $pos-y, $box-size, $box-size);
		$!context.stroke(preserve => True);

		$!context.rgb(|@!fill);
		$!context.fill();
	}

	method draw-key(Num $pos-x is copy, Num $pos-y, $box-size) {
		self.draw-square($pos-x, $pos-y, $box-size, @!border);
		$pos-x += $box-size + ($box-size / 2);

		$!context.rgb(0, 0, 0);
		my ($w, $h) = self.text-size($.description);
		$!context.move_to($pos-x, $pos-y + ($box-size / 2) + ($h / 2));
		$!context.show_text($.description);

		return $pos-y + $h + ($box-size * 2);
	}

	# Duplicate of the one in LifeCalendar
	method text-size(Str $text) {
		my $extents = $!context.text_extents($text);
		return ($extents.width, $extents.height);
	}
}

class	LayoutBox {
	has	Str	$.slug is built;
	has	Int	$.x is built is rw;
	has	Int	$.y is built is rw;
	has	Int	$.width is built is rw;
	has	Int	$.height is built is rw;
	has		$.context is built is rw;

	has	Num	@!fill is built;

	method	fill() {
		$!context.rgb(|@!fill);
		$!context.rectangle(0, 0, $!width, $!height);
		$!context.fill();
	}

	method	show-text(Str $text, $x is copy, $y) {
		my ($w, $h) = self.text-size($text);
		given $x {
			when 'centred' {
				$x = $.width / 2 - $w / 2;
			}
		}
		$!context.move_to($.x + $x, $.y + $y + $h);
		$!context.show_text($text);

		return $w, $h;
	}

	# Duplicate of the one in LifeCalendar
	method text-size(Str $text) {
		my $extents = $!context.text_extents($text);
		return ($extents.width, $extents.height);
	}

	method source-with-margins(LayoutBox $source, $top, $left is copy = Nil, $bottom is copy = Nil, $right is copy = Nil) {
		$left.defined   or $left   = $top;
		$bottom.defined or $bottom = $top;
		$right.defined  or $right  = $left;

		$.x = $source.x + $left;
		$.y = $source.y + $top;
		$.width = $source.width - ($left + $right);
		$.height = $source.height - ($top + $bottom);

		say "{self.slug} from {$source.slug}";
#		for [$source, self] {
#			printf "Item: %d, %d; %d, %d\n", .x, .y, .width, .height;
#		}
	}

	method show-border($r, $g, $b) {
		#return;
		say "Context: " ~ $!context.raku;
		$!context.line_width = 3;
		$!context.rgb($r, $g, $b);
		$!context.move_to($.x, $.y);

		$!context.rectangle($.x, $.y, $.width, $.height);
		$!context.stroke(preserve => True);

#		given self {
#			printf "Item: %d, %d; %d, %d\n", .x, .y, .width, .height;
#			print "In $r, $g, $b";
#		}
	}
}

class	LifeCalendar {
	has	Cairo::Context	$!context;

	has %!descriptions = %(
		xaxis => "Weeks of the year",
		yaxis => "Years of your life",
	);

	has %!font = %(
		name => "Brocha",
		bigsize => 40,
		smallsize => 16,
		tinysize => 14,
	);

	has Int $!max-title-size = 30;

	has Int $!y-margin = 144;
	has Int $!box-margin = 6;

	has Int $!min-age = 80;
	has Int $!max-age = 100;

	has Int $!num-columns = 52;

	has Int $!arrow-head-length = 36;
	has Int $!arrow-head-width = 8;

	has		%chart-key-index;
	has		@chart-key;
	has		%layout-boxes;

	has Real $!life-expectancy;
	has Real $!stddev;

	method generate-calendar(
		LCDate $birthdate,
		Str $title,
		Int $age,
		Str $filename,
		LCDate $darken-until-date,
		Str :$sidebar-text,
		Str :$subtitle-text,
		Real :$life-expectancy,
		Real :$stddev,
	) {
		$title.chars < $!max-title-size or die "Title can't be longer than {$!max-title-size} characters";
		($age < $!min-age or $age > $!max-age) and die "Invalid age, must be between {$!min-age} and {$!max-age}";

		$!life-expectancy = $life-expectancy;
		$!stddev = $stddev;

		my @layout-boxes = @(
			LayoutBox.new(
				slug => 'page',
				x => 0,
				y => 0,
				# A1 standard international paper size
				width => 1683,	# 594mm / 23 3/8 inches
				height => 2383,	# 841mm / 33 1/8 inches
				fill => @(1e0, 1e0, 1e0),	# white
			),
			LayoutBox.new(slug => 'working'),
#			LayoutBox.new(slug => 'left'),
#			LayoutBox.new(slug => 'right'),
		);
		my $page = @layout-boxes[0];

		# Set up surface and context
		say "Filename " ~ $filename;
		my $surface = Cairo::Surface::PDF.new(
			:$filename, 
			:width($page.width.Num), 
			:height($page.height.Num)
		);
		$!context = Cairo::Context.new($surface);

		for @layout-boxes -> $box {
			%!layout-boxes{$box.slug} = $box;
			$box.context = $!context;
		}
		my $working = %!layout-boxes<working>;
		$working.source-with-margins($page, 30);
		my $divider = 250;
		%!layout-boxes<left> = $working.clone(
			slug => 'left',
			width => $divider,
		);
		%!layout-boxes<right> = $working.clone(
			slug => 'right',
			x => $working.x + $divider,
			width => $working.width - $divider,
		);

		@!chart-key = @(
			KeyItem.new(
				slug => 'birthday',
				description => 'Week of your birthday',
				fill => @(0.5e0, 0.5e0, 0.5e0),
				context => $!context,
			),
			KeyItem.new(
				slug => 'newyear',
				description => 'First week of the new year',
				fill => @(0.8e0, 0.8e0, 0.8e0),
				context => $!context,
			),
			KeyItem.new(
				slug => 'past',
				description => 'Weeks in the past',
				fill => @(-0.4e0, -0.4e0, -0.4e0),
				context => $!context,
			),
			KeyItem.new(
				slug => 'future',
				description => "Weeks in the future",
				fill => @((1e0, 1e0, 1e0)),
				context => $!context,
			),
			"Std Deviations (Avg Lifespan)",
			KeyItem.new(
				slug => 'stddevbelow',
				description => "1 below",
				border => @((0.75e0, 0.75e0, 0e0)),	# Yellow
				context => $!context,
			),
			KeyItem.new(
				slug => 'stddevabove',
				description => "1 above",
				border => @((1e0, 0.5e0, 0e0)),		# Orange
				context => $!context,
			),
			KeyItem.new(
				slug => 'overstddevabove',
				description => "Over 1 above",
				border => @((1e0, 0e0, 0e0)),		# Red
				context => $!context,
			),
		);
		%!chart-key-index = @!chart-key.map: {
			given $_ {
				when KeyItem {
					$_.slug => $_
				}
			}
		};

		# Fill background with white
		#%!layout-boxes<page>.fill();

		### Write some text
		# Set up a font
		my $right-box = %!layout-boxes<right>;
		$!context.select_font_face(%!font<name>, Cairo::FONT_SLANT_NORMAL, Cairo::FONT_WEIGHT_BOLD);
		$!context.rgb(0, 0, 0);
		# Write the title
		$!context.set_font_size(%!font<bigsize>);
#		my ($w, $h) = self.text-size($title);
#		$!context.move_to(($!doc-width / 2) - ($w / 2), ($!y-margin / 2) - ($h / 2));
#		$!context.show_text($title);
		my (Any, $h) = $right-box.show-text($title, 'centred', 0);

		# Write the subtitle
		if $subtitle-text.defined {
			$!context.rgb(0.7, 0.7, 0.7);
			$!context.set_font_size(%!font<smallsize>);
#			($w, $h) = self.text-size($subtitle-text);
#			$!context.move_to(($!doc-width / 2) - ($w / 2), ($!y-margin / 2) - ($h / 2) + 15);
#			$!context.show_text($subtitle-text);
			$right-box.show-text($subtitle-text, 'centred', $h * 1.5 );
		}

		my $date = $birthdate.week-start();

#		say "bd {$birthdate.raku} ws {$date.raku}";

		# Draw 52x90 grid of squares
		my $x-margin = self.draw-grid($date, $birthdate, $age, $darken-until-date);

		if $sidebar-text.defined {
			# Draw text on sidebar
			$!context.set_font_size(%!font<smallsize>);
			$!context.rgb(0.7, 0.7, 0.7);
			$!context.rgb(0.7, 0.7, 0.7);
			$!context.rotate(-90 * π / 180);
			say "Sidebar text was: " ~ $sidebar-text;

#			my($w, $h) = self.text-size($sidebar-text);
#			$!context.move_to(($!doc-width - $x-margin) + 20, $!y-margin + $w + 100);
#			$!context.show_text($sidebar-text);
			$working.show-text($sidebar-text, 20, 100);
		}
#		%!layout-boxes<left>.show-border(1,0,0);
#		%!layout-boxes<right>.show-border(0,1,0);
#		$working.show-border(0,0,1);

		say "Showing page...";
		$surface.flush();
		$surface.finish();
		$surface.show_page();
	}

	=begin pod

	=head3 method draw-grid

		method draw-grid(Date $date is copy, Date $birthdate, Int $age, Str $darken-until-date)

	Draws the whole grid of 52x90 squares

	=end pod

	method draw-grid(LCDate $date is copy, LCDate $birthdate, Int $age, LCDate $darken-until-date) {
		# Set up age and start date
		my Int $num-rows = $age;
		my $start-date = $date;

		# Set up box size for little boxes
		my Num $box-size = (
			(%!layout-boxes<right>.height - ($!y-margin + 36)) / $num-rows).Num 
			- $!box-margin;

		### Do Key
		# Set up font
		$!context.set_font_size(%!font<tinysize>);
		$!context.select_font_face(%!font<name>, Cairo::FONT_SLANT_NORMAL, Cairo::FONT_WEIGHT_NORMAL);

		# Prep for initial position
		my $left-box = %!layout-boxes<left>;
		my Num $pos-x = $left-box.x.Num;
		my Num $pos-y = $left-box.y.Num;

		# Draw key
		for @chart-key -> $key-item {
			given $key-item {
				when Str {
					my ($w, $h) = self.text-size($key-item);
					$!context.move_to($pos-x, $pos-y + ($box-size / 2) + ($h / 2));
					$!context.show_text($key-item);
					$pos-y += $h + ($box-size * 2);
				}
				default {
					$pos-y = $key-item.draw-key($pos-x, $pos-y, $box-size);
				}
			}
		}

		### Draw grid and axes
		# Set up X margin for main grid
		my $right-box = %!layout-boxes<right>;
		my $date-str = $date.DateStr;
		my ($w, $h) = self.text-size($date-str);
		my Num $x-margin = $right-box.x + $w;
#		my Num $x-margin = ($layout-box.width - (($box-size + $!box-margin) * $!num-columns)) / 2;

		# Prep for initial position
		$pos-x = $x-margin / 4;
		$pos-y = $pos-x;

		# Draw column headings
		$!context.set_font_size(%!font<tinysize>);
		$!context.select_font_face(%!font<name>, Cairo::FONT_SLANT_NORMAL, Cairo::FONT_WEIGHT_NORMAL);

		$pos-x = $x-margin;
		$pos-y = $!y-margin.Num;
		for 0 ..^ $!num-columns -> $i {
			my $text = ($i + 1).Str;
			my ($w, $h) = self.text-size($text);
			$!context.move_to($pos-x + ($box-size / 2) - ($w / 2), $pos-y - $box-size);
			$!context.show_text($text);
			$pos-x += $box-size + $!box-margin;
		}

		# Draw rows
		$!context.set_font_size(%!font<tinysize>);
		$!context.select_font_face(%!font<name>, Cairo::FONT_SLANT_ITALIC, Cairo::FONT_WEIGHT_NORMAL);

		for 0 ..^ $num-rows -> $i {
			# Print row label
			$!context.rgb(0, 0, 0);
			my $date-str = $date.DateStr;
			my ($w, $h) = self.text-size($date-str);

			$!context.move_to($x-margin - $w - $box-size, $pos-y + (($box-size / 2) + ($h / 2)));
			$!context.show_text($date-str);

			# Draw the row boxes
			my @border;
			given True {
				when $i > ($!life-expectancy + $!stddev) {
					@border = @(1,0,0); # Red
				}
				when $i > $!life-expectancy {
					@border = @(1,0.5,0); # Orange
				}
				when $i > ($!life-expectancy - $!stddev) {
					@border = @(0.75,0.75,0); # Yellow
				}
				default {
					@border = @(0,0,0);
				}
			}
			self.draw-row($pos-y, $birthdate, $date, $box-size, $x-margin, $darken-until-date, @border);

			$pos-y += $box-size + $!box-margin;
			($i + 1) % 10 or $pos-y += $box-size / 4;
			#$date.week-increment(count => 52); # Didn't need to do this because it was already done
		}

		return $x-margin;
	}

	=begin pod
	=head3 method draw-row

		method draw-row($pos-y, Date $birthdate, Date $date is copy, $box-size, $x-margin, Str $darken-until-date)

	Draws a row of 52 squares, starting at pos_y

	=end pod
	method draw-row($pos-y, LCDate $birthdate, LCDate $date is copy, $box-size, $x-margin, LCDate $darken-until-date, @border) {
		my $pos-x = $x-margin;

		my $theday = $date.day;
		my $use-columns = $!num-columns;
		$date.week-increment(count => $use-columns);
		while ! $date.is-current-week($birthdate.month, $birthdate.day) {
			$date.week-increment;
			$use-columns++;
		}
		$date.week-increment(count => -$use-columns);
		if $date.day != $theday {
			$date.increment(1, 'd'); # There's a bug somewhere; when it comes back, it's one day earlier; this fixes that
		}

		for 0 ..^ $use-columns -> $i {
			my $key-slug;
			given True {
				when $date.is-current-week($birthdate.month, $birthdate.day) {
					$key-slug = 'birthday';
				}
				when $date.is-current-week(1, 1) {
					$key-slug = 'newyear'
				}
				when $darken-until-date && $date.is-future($darken-until-date) {
					$key-slug = 'past';
				}
				default {
					$key-slug = 'future';
				}
			}
			my $key-item = %!chart-key-index{$key-slug};
			$key-item.draw-square($pos-x, $pos-y, $box-size, @border);

			$pos-x += $box-size + $!box-margin;
			($i + 1) % 4 or $pos-x += $box-size / 4;
			$date.week-increment;
		}
	}

	method parse-darken-until-date(Str $date) {
		my $until-date = $date eq 'today'
				?? DateTime.now
				!! self.parse-date($date);

		return self.back-up-to-monday($until-date);
	}

	method text-size(Str $text) {
		my $extents = $!context.text_extents($text);
		return ($extents.width, $extents.height);
	}
}
