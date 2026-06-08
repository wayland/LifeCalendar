use v6.d;

use DateTime::Grammar;
use	Date::Names;
use	DateTime::Math;

grammar	LCDateGrammar {
	rule	TOP			{<daynumber><.separator><monthnumber><.separator><yearnumber> }
	token	separator	{<[/-]>}
	token	daynumber	{ \d\d }
	token	monthnumber	{\d\d}
	token	yearnumber	{\d\d\d\d}
}


class	LCDate {
	has	Date	$!date handles <day-of-week DateTime month day year Real>;
	has Int		$!week-start-day = 7; # Start week on Sunday

	submethod	TWEAK(:$from) {
		given $from {
			# If it's already a date, just use it
			when Date {
				$!date = $from;
			}
			# If it's a DateTime, get the Date
			when DateTime {
				$!date = $from.Date;
			}
			# If it's a Str, see what we can figure out
			when Str {
				when 'today' {
					$!date = DateTime.now.Date;
				}
				my $matches = LCDateGrammar.parse($from);
				my $namer = Date::Names.new: :lang<en>, :mset<mon3>;
				$!date = Date.new(
					$matches<yearnumber>, $matches<monthnumber>, $matches<daynumber>,
					formatter => sub ($self) {
						given $self {
							sprintf("%2s %s, %d", .day, $namer.mon(.month), .year);
						}
					},
				);
			}
			default {
				die "Unrecognised 'from' parameter type: {$from.WHICH}";
			}
		}
	}

	method	clone() {
#		say "Cloning" ~ $!date;
		my $new = self.new(from => $!date);

		return $new;
	}

	method	DateStr() {
		$!date.Str;
	}

	method	raku() {
		callsame() ~ "(from => {$!date.raku})";
	}

	# Was back-up-to-monday
	method week-start() {
		my $date = self.clone;
		while $date.day-of-week != $!week-start-day {
#			say "cmp {$date.day-of-week} ## {$!week-start-day}";
			$date -= Duration.new(to-seconds(1, 'd'));
		}
		return $date;
	}

	method is-future(LCDate $date) {
		return self.DateTime < $date.DateTime;
	}

	=begin pod
	=head3 method is-current-week

		method is-current-week(Int $month, Int $day)

	Given the current date, and a month and a day, it decides whether that
	month/day are in the current week or not.

	=end pod
	method is-current-week(Int $month, Int $day) {
		my $end = (self.DateTime + Duration.new(to-seconds(1, 'w'))).Date;
		my @ret;

#		say "===";
		for self.year, self.year + 1 -> $year {
			try {
				my $date = Date.new(:$year, :$month, :$day);
#				say $!date ~ "## $date ## $end";
#				say $!date.raku ~ "## {$date.raku} ## {$end.raku}";
#				say $!date <= $date;
#				say $date < $end;
				@ret.push: $!date <= $date < $end;
			}
			CATCH {
				when Exception {
					if ($month == 2) && ($day == 29) {
						# Handle edge case for birthday being on leap year day
						my $date = Date.new(:$year, :$month, :$day - 1);
						@ret.push: self <= $date < $end;

					} else {
						$_.throw;
					}
				}
			}
		}
#		say "ret: " ~ @ret.any.Bool;

		return @ret.any.Bool;
	}

	method parse-date(Str $date) {
		my @formats = ['dd/MM/yyyy', 'dd-MM-yyyy'];

		for @formats -> $format {
			try {
				my $ret = DateTime::Parse::parse($date.strip, :format($format));
				return $ret if $ret;
			}
			CATCH {
				when Exception {
					Exception.new("Incorrect date format: must be dd-mm-yyyy or dd/mm/yyyy").throw;
				}
			}
		}

		die "Incorrect date format: must be dd-mm-yyyy or dd/mm/yyyy";
	}

	method	week-increment(Int :$count = 1) {
		$!date = ($!date.DateTime + Duration.new(to-seconds($count, 'w'))).Date;
	}

	method	year-increment(Int :$count = 1) {
		$!date = ($!date.DateTime + Duration.new(to-seconds($count, 'y'))).Date;
	}

	method increment(Int $count, Str $unit) {
		$!date = ($!date.DateTime + Duration.new(to-seconds($count, $unit))).Date;
	}
}

multi sub	infix:<->(LCDate:D $a, Duration:D $b --> LCDate:D) {
	return LCDate.new(from => ($a.DateTime - $b).Date);
}

#multi sub	infix:<<>(LCDate:D $a, LCDate:D $b --> Bool) {
#	return $a.DateTime < $b.DateTime;
#}
