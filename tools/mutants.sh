#!/bin/bash
# Copyright 2026 The scrawl contributors
# SPDX-License-Identifier: Apache-2.0

# Shows that scrawl's tests find defects: breaks one thing in each of many copies of the can, and checks that the test named for
# it fails. The copies are packages of one build, which runs JOBS actions at a time (default 4).
#
#   tools/mutants.sh WORK [NAME...]
#
# WORK, which must not exist, gets the copies and the logs. NAMEs run only those defects. The tests run with proofs off, since no
# contract says what a drawing looks like.

set -euo pipefail
root=$(dirname "$(dirname "$(realpath "$0")")")
[ $# -ge 1 ] || { echo "usage: $0 WORK [NAME...]" >&2; exit 2; }
[ ! -e "$1" ] || { echo "error: $1 exists" >&2; exit 1; }
mkdir -p "$1"
work=$(realpath "$1")
shift
only=" $* "
names=()
finders=()

is_wanted() { [ "$only" = "  " ] || [[ $only == *" $1 "* ]]; }

# copy NAME: a package with the can's code, whose proofs are off.
copy() {
  mkdir "$work/$1"
  cp -r "$root/src" "$root/specs" "$root/proofs" "$work/$1/"
  sed -E 's/^(rattle_library|rattle_test)\($/&\n    proved = False,/' "$root/BUILD.bazel" > "$work/$1/BUILD.bazel"
}

# mutant NAME TEST FILE OLD NEW: OLD must be in FILE exactly once.
mutant() {
  local name=$1 test=$2 file=$3 old=$4 new=$5 source rest
  source=$(cat "$root/src/$file"; echo .)
  source=${source%.}
  rest=${source#*"$old"}
  [ "$rest" != "$source" ] || { echo "error: $name: $file has no such text" >&2; exit 1; }
  [ "${rest#*"$old"}" = "$rest" ] || { echo "error: $name: $file has that text more than once" >&2; exit 1; }
  grep -F "fn $test()" "$root/src/tests.rt" > /dev/null || { echo "error: $name: there is no test $test" >&2; exit 1; }
  is_wanted "$name" || return 0
  names+=("$name")
  finders+=("$test")
  copy "$name"
  printf '%s' "${source/"$old"/"$new"}" > "$work/$name/src/$file"
}

cp "$root/MODULE.bazel" "$work/"
copy unbroken

mutant first-line a_first_step_that_is_no_move_has_a_place path.rt 'self.steps.push(Step::Move(to));
                    return;' 'self.steps.push(Step::Move(to));'
mutant first-quad a_first_step_that_is_no_move_has_a_place path.rt 'Step::Quad(control, _) => self.steps.push(Step::Move(control)),' 'Step::Quad(_, to) => self.steps.push(Step::Move(to)),'
mutant first-cubic a_first_step_that_is_no_move_has_a_place path.rt 'Step::Cubic(control, _, _) => self.steps' 'Step::Cubic(_, control, _) => self.steps'
mutant first-arc a_first_step_that_is_no_move_has_a_place path.rt 'Step::Arc(_) | Step::Close => return,' 'Step::Arc(arc) => self.steps.push(Step::Move(arc.to())),
                Step::Close => return,'
mutant contains-close a_point_is_inside_as_its_pixel_is_covered path.rt 'turns = turns.saturating_add(crossing(pen.at, pen.start, point));' ''
mutant contains-way rules_say_what_is_inside path.rt '} else {
        -1
    }' '} else {
        1
    }'
mutant even-odd rules_say_what_is_inside path.rt 'turns & 1 == 1' 'turns != 0'
mutant arc-line arcs_go_as_far_as_they_are_told path.rt 'self.line_to(on(center, radii, rotation, start));' 'self.move_to(on(center, radii, rotation, start));'
mutant arc-limit arcs_go_as_far_as_they_are_told path.rt 'held(real(sweep).max(real(-360.0)).min(real(360.0)))' 'sweep'
mutant arc-pieces arcs_go_as_far_as_they_are_told path.rt 'if size > real(240.0) {
            3' 'if size > real(240.0) {
            1'
mutant arc-two-pieces arcs_go_as_far_as_they_are_told path.rt '} else if size > real(120.0) {
            2' '} else if size > real(200.0) {
            2'
mutant arc-way arcs_go_as_far_as_they_are_told path.rt 'false, sweep > 0.0,' 'false, true,'
mutant ellipse-turned bounds_are_around_curves_and_not_their_control_points path.rt '(c * x - s * y)' '(c * x + s * y)'
mutant radii-shrink corners_are_round_by_their_own_radii path.rt 'if sum > side {' 'if false {'
mutant radii-sign corners_are_round_by_their_own_radii path.rt '(real(p.x()).max(zero), real(p.y()).max(zero))' '(real(p.x()), real(p.y()))'
mutant radii-order corners_are_round_by_their_own_radii path.rt 'radius(radii[1]), radius(radii[2])' 'radius(radii[2]), radius(radii[1])'
mutant rounded-left corners_are_round_by_their_own_radii path.rt '(real(x).min(real(x) + real(width)), ' '(real(x), '
mutant quad-curve bounds_are_around_curves_and_not_their_control_points path.rt '(u * u, u * t * real(2.0), t * t)' '(u * u, u * t, t * t)'
mutant cubic-curve bounds_are_around_curves_and_not_their_control_points path.rt 'u * u * t * real(3.0), u * t * t * real(3.0)' 'u * u * t, u * t * t'
mutant flat-arcs an_ellipse_has_its_area_at_every_size path.rt '(radius * real(scale) * real(128.0)).sqrt()' '(radius * real(scale)).sqrt() * real(0.5)'
mutant apart lines_meet_by_their_joins path.rt '* real(scale) > real(0.0000152587890625)' '> real(0.0)'
mutant origin masks_lie_anywhere_and_in_each_other fill.rt '(real(high.x()) - x, real(high.y()) - y)' '(real(high.x()), real(high.y()) - y)'
mutant crossed-columns a_drawing_crosses_its_most_pixels fill.rt '.saturating_add(columns.unsigned_abs())' ''
mutant clip-top what_is_outside_of_the_picture_still_bounds_the_path fill.rt 'if y0 < zero { (x0 - y0 * slope, zero) }' 'if y0 < zero { (x0, zero) }'
mutant clip-bottom what_is_outside_of_the_picture_still_bounds_the_path fill.rt 'if y1 > bottom { (x0 + (bottom - y0) * slope, bottom) }' 'if y1 > bottom { (x1, bottom) }'
mutant clip-left what_is_outside_of_the_picture_still_bounds_the_path fill.rt 'if (ax < edge) != (bx < edge) {' 'if false {'
mutant direction rules_say_what_is_inside fill.rt '(to, from, -1i64)' '(to, from, 1i64)'
mutant crossings what_shapes_share_is_covered_once fill.rt 'self.cuts.push(meeting(other, side, from, to));' ''
mutant meeting what_shapes_share_is_covered_once fill.rt '    from.saturating_add(part)
' '    from.saturating_add(part / 2)
'
mutant budget no_row_takes_more_steps_than_its_lines_allow fill.rt 'let most = self.group.len().saturating_mul(HEIGHTS);' 'let most = self.group.len().saturating_mul(HEIGHTS * 4);'
mutant budget-slabs no_row_takes_more_steps_than_its_lines_allow fill.rt 'if taken.saturating_add(sides) > most {' 'if false {'
mutant heights-place a_crowded_row_is_near_its_areas fill.rt '.saturating_add(FINE / 128);' ';'
mutant heights-only a_pixel_is_covered_by_its_area fill.rt 'if self.find_cuts(top, bottom) {' 'if false {'
mutant group-level a_pixel_is_covered_by_its_area fill.rt 'if top == bottom && (top_x == bottom_x || top % FINE == 0) {' 'if top == bottom {'
mutant group-gap a_pixel_is_covered_by_its_area fill.rt 'if is_inside(turns, rule) {
                let edge' 'if false {
                let edge'
mutant group-turns a_pixel_is_covered_by_its_area fill.rt 'frame.turns = frame.turns.saturating_add(piece.turn);' ''
mutant group-right a_crowded_row_is_near_its_areas fill.rt 'frame.right = frame.right.max(right);' ''
mutant group-end rules_say_what_is_inside fill.rt '    if is_in {
        trapezoid' '    if false {
        trapezoid'
mutant rounding a_pixel_is_covered_by_its_area fill.rt '.saturating_add(FULL / 2) / FULL' '/ FULL'
mutant runs a_pixel_is_covered_by_its_area fill.rt 'let whole = height.saturating_mul(FINE * 2);' 'let whole = height.saturating_mul(FINE);'
mutant corner a_pixel_is_covered_by_its_area fill.rt '.saturating_sub(corner)' ''
mutant next-lines a_line_takes_no_time_where_it_is_not fill.rt 'self.active.retain(|line| line.bottom > top);' ''
mutant cap-square lines_end_by_their_caps stroke.rt 'Cap::Square => {
                shape.push(moved(at, (side.0 + along.0' 'Cap::Square => {
                shape.push(moved(at, (side.0'
mutant cap-round lines_end_by_their_caps stroke.rt 'Cap::Round => self.round(at, side, -PI, &mut shape),' 'Cap::Round => self.round(at, side, PI, &mut shape),'
mutant cap-first lines_end_by_their_caps stroke.rt 'strip.is_closed || self.end(from, back(along), sink)' 'strip.is_closed || self.end(from, along, sink)'
mutant join-limit lines_meet_by_their_joins stroke.rt 'ratio <= self.miter_limit' 'true'
mutant join-default lines_meet_by_their_joins stroke.rt 'miter_limit: 4.0' 'miter_limit: 1.0'
mutant join-back a_line_that_turns_back_ends_by_its_join stroke.rt 'if cross == zero { -PI }' 'if cross == zero { PI }'
mutant turned a_stroke_covers_itself_once stroke.rt 'other.reverse();' ''
mutant shape-turned lines_end_by_their_caps stroke.rt '(sin, cos) = (real(sin), real(cos));
            out.push(moved(center, (start.0 * cos - start.1 * sin' '(sin, cos) = (real(sin), real(cos));
            out.push(moved(center, (start.0 * cos + start.1 * sin'
mutant dot-square a_subpath_without_a_length_is_a_dot stroke.rt '[(-h, -h), (h, -h), (h, h), (-h, h)]' '[(-h, -h), (h, -h), (h, zero), (-h, zero)]'
mutant dot-butt a_subpath_without_a_length_is_a_dot stroke.rt 'match self.cap {
            Cap::Butt => return true,
            Cap::Square => {
                for' 'match self.cap {
            Cap::Butt | Cap::Square => {
                for'
mutant outline-limit a_drawing_has_its_most_lines stroke.rt 'if *count > MAX_LINES {
                    return false;
                }' ''
mutant dash-odd dashes_follow_their_lengths dash.rt 'if out.len() % 2 == 1 {' 'if false {'
mutant dash-offset dashes_follow_their_lengths dash.rt 'if rest < real(0.0) { rest + real(self.total) } else { rest }' 'if rest < real(0.0) { real(0.0) } else { rest }'
mutant dash-below dashes_follow_their_lengths dash.rt 'if length < 0.0 {
                return None;
            }' ''
mutant dash-rest dashes_follow_their_lengths dash.rt 'place.left = held(real(place.left) - rest);' ''
mutant dash-anew each_subpath_begins_its_dashes_anew dash.rt 'let mut place = start;
            let Some' 'let mut place = self.after(start.index);
            let Some'
mutant dash-dot a_dash_of_no_length_is_a_dot dash.rt 'let is_dot = length == 0.0 && skip == real(0.0) && index % 2 == 0;' 'let is_dot = false;'
mutant dash-whole a_dash_goes_on_over_the_beginning_of_a_closed_line dash.rt 'None => out.push(strip.clone()),' 'None => out.push(Strip { nodes: piece, is_closed: false }),'
mutant dash-place dashes_are_measured_along_curves dash.rt 'real(place.left) - rest)' 'real(place.left) - rest * real(0.98))'
mutant spread-repeat a_gradient_goes_along_its_line gradient.rt 'if rest < real(0.0) { rest + period } else { rest }' 'rest'
mutant spread-reflect a_gradient_goes_along_its_line gradient.rt 'length * real(2.0)' 'length'
mutant gradient-mapped a_gradient_goes_along_its_line gradient.rt 'Some(first.then(&then))' 'Some(then.then(&first))'
mutant stop-order stops_stand_in_their_order gradient.rt 'if at < last.at { last.at } else { at }' 'at'
mutant stop-edge stops_stand_in_their_order gradient.rt 'stop.at <= place' 'stop.at < place'
mutant middle-power a_stop_has_a_middle gradient.rt 'real(-1.0) / real(held(middle).log2())' 'middle'
mutant mixed-again colors_are_mixed_where_they_are_told_to_be gradient.rt 'before = Some(stop.color);' ''
mutant focus-inside a_radial_gradient_goes_from_its_focus_to_its_circle gradient.rt 'if distance > most && radius > 0.0 {' 'if false {'
mutant focus a_radial_gradient_goes_from_its_focus_to_its_circle gradient.rt '.sqrt() - b) / a)' '.sqrt() + b) / a)'
mutant conic-start a_conic_gradient_goes_around_its_center gradient.rt ' - real(start) / real(360.0)' ''
mutant conic-below a_conic_gradient_goes_around_its_center gradient.rt 'if turn < real(0.0) { turn + real(1.0) } else { turn }' 'turn'
mutant times colors_are_multiplied_and_rounded pixel.rt '.saturating_add(128);' '.saturating_add(127);'
mutant divided colors_are_multiplied_and_rounded pixel.rt '.saturating_add(a >> 1)' ''
mutant premultiplied colors_are_multiplied_and_rounded pixel.rt 'Pixel { r: red.min(alpha)' 'Pixel { r: red'
mutant over blends_follow_their_formulas pixel.rt 'under.scaled(self.a.abs_diff(255))' 'under.scaled(self.a)'
mutant replace blends_follow_their_formulas paint.rt 'pixel.scaled(cover).plus(under.scaled(cover.abs_diff(255)))' 'pixel.scaled(cover)'
mutant erase blends_follow_their_formulas paint.rt 'times(pixel.alpha(), cover).abs_diff(255)' 'cover.abs_diff(255)'
mutant opacity-range opacity_and_masks_thin_a_paint paint.rt '.max(real(0.0)).min(real(1.0))' '.abs()'
mutant size-zero pictures_have_a_size picture.rt 'width > 0 && height > 0 && ' ''
mutant size-side pictures_have_a_size picture.rt 'width <= MAX_SIDE && height <= MAX_SIDE && ' ''
mutant size-pixels pictures_have_a_size picture.rt ' && width.saturating_mul(height) <= MAX_PIXELS' ''
mutant data-length bytes_make_a_picture_if_no_color_is_above_its_alpha picture.rt 'if data.len() != width' 'if data.len() < width'
mutant data-alpha bytes_make_a_picture_if_no_color_is_above_its_alpha picture.rt 'if r > a || g > a || b > a {' 'if r > a || g > a {'
mutant pixel-column pixels_can_be_set picture.rt 'if x < self.width && y < self.height' 'if y < self.height'
mutant sample-half pixels_are_mixed_between_their_centers picture.rt 'let steps = steps.saturating_sub(128);' ''
mutant sample-pad pixels_are_mixed_between_their_centers picture.rt 'Spread::Pad => at.max(0).min(last),' 'Spread::Pad => at.max(0),'
mutant sample-reflect a_paint_moves_with_its_path picture.rt 'if at > last { period.saturating_sub(1).saturating_sub(at) }' 'if at > last { period.saturating_sub(at) }'
mutant mask-within masks_lie_anywhere_and_in_each_other mask.rt 'times(*cell, other.get(moved(self.x, column), moved(self.y, row)))' 'other.get(moved(self.x, column), moved(self.y, row))'
mutant mask-column masks_lie_anywhere_and_in_each_other mask.rt 'if column >= self.width {
            return 0;
        }' ''
mutant mask-left masks_lie_anywhere_and_in_each_other mask.rt 'if x < self.x || y < self.y {' 'if y < self.y {'
mutant error-text errors_say_what_is_wrong error.rt '"the drawing has too many lines"' '"too long"'
mutant mapped a_mapped_path_is_drawn_as_through_the_matrix path.rt 'steps.push(step.mapped(matrix));' 'steps.push(*step);'
mutant towards-alpha no_color_comes_above_its_alpha pixel.rt 'a: way(self.a, other.a)' 'a: self.a'
mutant outline-mapped a_stroke_has_an_outline stroke.rt '                    let point = matrix.apply(point);
' ''
mutant strip-close a_closed_line_has_joins_and_no_ends path.rt 'out.push(Strip { nodes: current, is_closed: true });' 'out.push(Strip { nodes: current, is_closed: false });'
mutant bend-last a_corner_right_behind_a_bend_is_a_corner path.rt '                if let Some(last) = current.last_mut() {
                    last.is_bend = false;
                }
' ''
mutant stretch the_most_that_a_matrix_stretches_is_known real.rt 'size((a + d) / two, (b - c) / two)' 'size((a + d) / two, (b + c) / two)'
mutant size the_most_that_a_matrix_stretches_is_known real.rt 'held(real(held(x).hypot(held(y))))' 'held((x * x + y * y).sqrt())'
mutant bend inside_of_a_curve_the_pen_turns stroke.rt 'if node.is_bend { Join::Round } else { self.join }' 'self.join'
mutant bend-corner a_corner_right_behind_a_bend_is_a_corner stroke.rt 'last.is_bend = last.is_bend && node.is_bend' 'last.is_bend = last.is_bend || node.is_bend'
mutant dash-over a_dash_goes_on_over_the_beginning_of_a_closed_line dash.rt 'if strip.is_closed && is_dash(start) && !is_over && !is_begun {
' 'if false {
'
mutant dash-end a_dash_that_ends_where_its_closed_line_does_has_no_join_there dash.rt 'let is_over = place.left <= near;' 'let is_over = false;'
mutant dash-end-curve a_dash_that_ends_where_its_closed_line_does_has_no_join_there dash.rt 'hair = hair + shortfall(from, to, scale);' ''
mutant dash-end-scale a_dash_that_ends_where_its_closed_line_does_has_no_join_there stroke.rt 'pattern.cut(&strips, stretch(matrix), most)?' 'pattern.cut(&strips, 1000.0, most)?'
mutant dash-none a_subpath_without_a_length_is_a_dot_if_the_pattern_begins_with_a_dash dash.rt '            if !has_length {
                if is_dash(start) {' '            if !has_length {
                if false {'
mutant dash-none-gap a_subpath_without_a_length_is_a_dot_if_the_pattern_begins_with_a_dash dash.rt '            if !has_length {
                if is_dash(start) {' '            if !has_length {
                piece = vec![origin];
                if true {'
mutant mixed-straight colors_are_mixed_where_they_are_told_to_be gradient.rt 'to.is_plain && self.space == Space::Srgb && ' 'to.is_plain && '
mutant mixed-plain colors_outside_of_srgb_are_mixed_before_they_are_brought_in gradient.rt 'let is_plain = before.is_in_gamut(Space::Srgb) && color.is_in_gamut(Space::Srgb);' 'let is_plain = true;'
mutant radius-none a_radial_gradient_goes_from_its_focus_to_its_circle gradient.rt 'if !(r > real(0.0)) {
                    return None;
                }' ''
mutant no-length a_gradient_without_a_size_is_its_last_color gradient.rt 'if !(square > real(0.0)) {
                    return None;' 'if !(square > real(0.0)) {
                    return Some(0.0);'
mutant no-place a_gradient_without_a_size_is_its_last_color_however_it_spreads gradient.rt 'None => last.last,' 'None => self.color_at(f64::MAX),'
mutant after-close a_step_behind_a_close_begins_where_the_subpath_did path.rt 'step.end().unwrap_or(self.start);
        if' 'step.end().unwrap_or(self.at);
        if'
mutant bounds-from bounds_are_around_curves_and_not_their_control_points path.rt 'around(Some(around(found, from)), pen.at)' 'around(found, pen.at)'
mutant bounds-quad bounds_are_around_curves_and_not_their_control_points path.rt 'inner((a - b) / (a - b - (b - c)))' 'inner(a - a)'
mutant bounds-root bounds_and_the_inside_are_those_of_fine_lines path.rt '(inner(sum / a), inner(c / sum))' '(inner(sum / a), None)'
mutant bounds-arc bounds_and_the_inside_are_those_of_fine_lines path.rt 'if sweep < real(0.0) { start - angle } else { angle - start }' 'angle - start'
mutant contains-move a_point_is_inside_as_its_pixel_is_covered path.rt 'turns = turns.saturating_add(crossing(before.at, before.start, point));' 'turns = turns;'
mutant contains-order bounds_and_the_inside_are_those_of_fine_lines path.rt 'if b < a => [Some(b), Some(a)]' 'if b < a => [Some(a), Some(b)]'
mutant contains-half bounds_and_the_inside_are_those_of_fine_lines path.rt 'if is_above(at.y()) == is_above(start.y()) {' 'if is_above(at.y()) == is_above(stop.y()) {'
mutant contains-hull bounds_and_the_inside_are_those_of_fine_lines path.rt 'let r = real(ellipse.radii().x()).max(' 'let r = real(ellipse.radii().x()).min('
mutant contains-right bounds_and_the_inside_are_those_of_fine_lines path.rt '|| high.x() <= point.x() {' '|| low.x() <= point.x() {'
mutant corners-rest a_rectangle_is_covered_as_by_its_lines path.rt 'Step::Line(to) if to == a => {}' 'Step::Line(_) => {}'
mutant corners-side a_rectangle_is_covered_as_by_its_lines path.rt 'c.1 == d.1 && d.0 == a.0;' 'd.0 == a.0;'
mutant lines-allowed no_drawing_takes_more_than_it_may path.rt 'has_room(count, most)?;' 'has_room(count, u64::MAX)?;'
mutant lines-made no_drawing_takes_more_than_it_may path.rt 'let limit = limit.saturating_add(2);' 'let limit = u32::MAX;'
mutant line-limit a_drawing_has_its_most_lines fill.rt 'if count > MAX_LINES {' 'if count > MAX_LINES * 2 {'
mutant crossed-limit a_drawing_crosses_its_most_pixels fill.rt 'if self.crossed() > MAX_CROSSED || self.rows.saturating_add' 'if self.crossed() > MAX_CROSSED * 2 || self.rows.saturating_add'
mutant pixels-allowed no_drawing_takes_more_than_it_may fill.rt 'if work > most { Err' 'if work > most.saturating_add(1) { Err'
mutant pixels-counted a_drawing_says_what_it_took part.rt '        } else {
            1
        }' '        } else {
            32
        }'
mutant mask-counted a_drawing_says_what_it_took fill.rt 'Drawn { x: 0, y: 0, width, height, ..self }' 'self'
mutant flat-first a_rectangle_is_covered_as_by_its_lines fill.rt '*cell = first;' '*cell = last;'
mutant flat-part a_rectangle_is_covered_as_by_its_lines fill.rt 'if part != self.part {' 'if self.part == 0 {'
mutant flat-down a_rectangle_is_covered_as_by_its_lines fill.rt 'let last = end((self.to.0.saturating_sub(1) / FINE)' 'let last = end((self.to.0 / FINE)'
mutant columns-moved a_rectangle_is_covered_as_by_its_lines fill.rt 'line.bottom_x = line.bottom_x.saturating_sub(before);' 'line.bottom_x = line.bottom_x;'
mutant area-from a_part_draws_what_the_picture_does_and_nothing_else fill.rt 'let from = a.max(b);' 'let from = a;'
mutant drawn-place a_part_draws_what_the_picture_does_and_nothing_else fill.rt 'x: at(area.x, left)' 'x: left'
mutant fill-side a_long_picture_is_a_source_and_drawn_in_by_parts fill.rt 'if area.width > MAX_SIDE || area.height > MAX_SIDE {' 'if false {'
mutant stroke-side a_long_picture_is_a_source_and_drawn_in_by_parts part.rt 'if area.width > MAX_SIDE || area.height > MAX_SIDE {' 'if false {'
mutant long-picture a_long_picture_is_a_source_and_drawn_in_by_parts picture.rt 'if !is_held(width, height) {' 'if !is_size(width, height) {'
mutant mask-bytes a_mask_may_be_made_of_bytes mask.rt 'if data.len() != width' 'if data.len() > width'
mutant mask-bytes-from a_mask_may_be_made_of_bytes mask.rt 'self.data.get(start.saturating_add(column)..' 'self.data.get(start..'
mutant opacity opacity_and_masks_thin_a_paint paint.rt 'if share == 255 { pixel } else { pixel.scaled(share) }' 'pixel'
mutant center a_paint_moves_with_its_path paint.rt 'x + real(0.5)' 'x'
mutant upright a_picture_has_the_same_colors_drawn_as_sampled paint.rt 'if b == 0.0 && c == 0.0 {' 'if true {'
mutant line-varies a_gradient_has_the_same_colors_drawn_as_asked_for paint.rt '(*across != 0.0, *down != 0.0)' '(*across != 0.0, false)'
mutant line-slope a_gradient_has_the_same_colors_drawn_as_asked_for gradient.rt 'way(real(c), real(d))' 'way(real(d), real(c))'
mutant draw-opacity a_picture_is_laid_over_another part.rt 'lay(cell, read(pixel), opacity);' 'lay(cell, read(pixel), 255);'
mutant draw-mask a_picture_is_laid_over_another part.rt 'times(opacity, share)' 'opacity'
mutant draw-skipped a_small_picture_is_laid_over_a_large_one_anywhere part.rt 'picture.row(area.x.abs_diff(x) as usize,' 'picture.row(0,'
mutant draw-row a_small_picture_is_laid_over_a_large_one_anywhere part.rt 'row.abs_diff(y) as usize);' 'by);'
mutant draw-edge a_part_draws_what_the_picture_does_and_nothing_else part.rt '.take(area.width);' ';'
mutant fill-mask opacity_and_masks_thin_a_paint part.rt 'times(cover, shares.get(column).copied().unwrap_or(0))' 'cover'
mutant mask-place a_part_draws_what_the_picture_does_and_nothing_else part.rt 'x.abs_diff(left) as usize)' '0)'
mutant only-mask opacity_and_masks_thin_a_paint part.rt 'if mask.is_none() && paint.is_over()' 'if paint.is_over()'
mutant only-over blends_follow_their_formulas part.rt 'if mask.is_none() && paint.is_over()' 'if mask.is_none()'
mutant lay-moved a_mask_may_be_made_of_bytes part.rt 'shape.area(x, y)' 'shape.area(x, 0)'
mutant error-first after_an_error_nothing_is_drawn part.rt '        let mut lines = Lines::new(area, self.most, path.steps()' '        self.picture.clear(Pixel::transparent());
        let mut lines = Lines::new(area, self.most, path.steps()'
mutant join-side lines_meet_by_their_joins stroke.rt 'in front of the first line.
        let is_right = cross > zero;' 'in front of the first line.
        let is_right = cross < zero;'
mutant join-round lines_meet_by_their_joins stroke.rt '{ -PI } else { held(cross).atan2(held(dot)) }' '{ -PI } else { held(cross).atan2(held(-dot)) }'
mutant join-last a_closed_line_has_joins_and_no_ends stroke.rt 'if strip.is_closed { self.corner(first, last, along, sink) }' 'if strip.is_closed { true }'
mutant join-back-seen a_line_that_turns_back_ends_by_its_join stroke.rt 'if cross == zero && dot >= zero {
            return true;' 'if cross == zero {
            return true;'
mutant stroke-room a_drawing_has_its_most_lines stroke.rt 'if !pen.follow(strip, sink) {
            return Err(sink.refusal());
        }' 'let _ = pen.follow(strip, sink);'
mutant band-fold a_curve_has_the_stroke_of_its_lines stroke.rt '|| !(inner <= band.room && inner <= length)' ''
mutant band-inside a_curve_has_the_stroke_of_its_lines stroke.rt 'inside.push(meeting);' 'inside.push(node.at);'
mutant band-corner lines_meet_by_their_joins stroke.rt 'if !node.is_bend || !(dot' 'if !(dot'
mutant band-lines a_map_of_curves_has_a_stroke stroke.rt 'if !node.is_bend || !(dot' 'if true || !(dot'
mutant dash-count dashes_are_counted_over_all_subpaths dash.rt 'has_room(passed.count, passed.most)?;' 'has_room(passed.count / 2, passed.most)?;'
mutant turn-most no_drawing_takes_more_than_it_may stroke.rt 'lines_of_turn(self.half, sweep, self.scale).min(self.most);' 'lines_of_turn(self.half, sweep, self.scale);'
mutant steps-allowed each_step_counts_even_if_it_draws_nothing fill.rt 'let Some(most) = most.checked_sub(steps) else { return Err(DrawError::TooMuch) };' ''
mutant steps-counted each_step_counts_even_if_it_draws_nothing fill.rt '(self.most, self.steps.saturating_add(self.count as u64)' '(self.most, (self.count as u64)'
mutant pattern-counted each_step_counts_even_if_it_draws_nothing part.rt 'path.steps().len().saturating_add(stroke.lengths())' 'path.steps().len()'

mutant half-mixed a_color_half_way_between_two_bytes_is_the_higher_one pixel.rt 'real(0.50000095367431640625)' 'real(0.5)'
mutant half-plain a_color_half_way_between_two_bytes_is_the_higher_one pixel.rt '.saturating_add(2147487744);' '.saturating_add(2147483648);'
mutant fall-rest a_line_is_followed_to_where_it_is fill.rt 'let is_more = rest >= self.length;' 'let is_more = rest > self.length;'
mutant fall-side a_line_is_followed_to_where_it_is fill.rt 'way: small(way.saturating_mul(side)),' 'way: small(way),'
mutant fall-end a_line_is_followed_to_where_it_is fill.rt 'saturating_sub(height).saturating_sub(1).max(0)' 'saturating_sub(height).max(0)'
mutant rows-ends no_drawing_takes_far_more_steps_than_it_counts fill.rt '.saturating_add(beside.saturating_mul(*ends as i64).saturating_mul(2))' ''
mutant rows-crossing no_drawing_takes_far_more_steps_than_it_counts fill.rt 'lines.saturating_mul(lines.saturating_sub(8).max(0)).saturating_mul(most) / 16' 'lines.saturating_mul(0)'
mutant rows-shared no_drawing_takes_far_more_steps_than_it_counts fill.rt 'count.saturating_add(steps / 6)' 'count'
mutant settle a_crowded_row_is_taken_at_64_heights fill.rt '                settle(&mut self.places, &mut self.falls);' ''
mutant level-box a_crowded_row_is_taken_at_64_heights fill.rt 'add(last, to.saturating_sub(last.saturating_mul(FINE)));' ''
mutant digits a_crowded_row_is_taken_at_64_heights fill.rt 'for shift in [2u32, 10, 18, 26] {' 'for shift in [2u32, 10] {'
mutant digits-many a_crowded_row_is_taken_at_64_heights fill.rt 'for shift in [2u32, 14, 26] {' 'for shift in [2u32] {'

[ ${#names[@]} -gt 0 ] || { echo "error: no defect has such a name" >&2; exit 1; }
status=0
(cd "$work" && "$root/tools/bazel.sh" test --keep_going --jobs="${JOBS:-4}" --test_output=errors //...) > "$work/build.log" 2>&1 || status=$?
(cd "$work" && "$root/tools/bazel.sh" shutdown)
log_of() { echo "$work/bazel-testlogs/$1/scrawl_test/test.log"; }

# Bazel's status is 3 when only tests fail.
[ "$status" = 3 ] || { echo "error: the build ended with $status: see $work/build.log" >&2; exit 1; }
grep -E '^//unbroken:scrawl_test .*PASSED' "$work/build.log" > /dev/null ||
  { echo "error: the tests do not pass on the code as it is: see $work/build.log" >&2; exit 1; }

missed=0
for i in "${!names[@]}"; do
  name=${names[i]}
  finder=${finders[i]}
  if grep -E "$finder.*(FAILED|failed)|(FAILED|failed).*$finder" "$(log_of "$name")" > /dev/null; then
    echo "found   $name: the test $finder fails"
  else
    echo "MISSED  $name: the test $finder does not fail: see $(log_of "$name")"
    missed=1
  fi
done
[ $missed = 0 ] || exit 1
echo "every defect was found: ${#names[@]}"
