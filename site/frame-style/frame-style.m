// SPDX-License-Identifier: GPL-3.0-or-later
//
// Rounded corners, a border and a native drop shadow for an Emacs frame on
// macOS, plus "fields" drawn over parts of it (tinted rounded rectangles with
// their own border and shadow).  Emacs's NS port has no frame parameter for
// any of these, so they are set on the frame's NSWindow and on the layer
// Emacs draws into.  Everything runs on the main thread, where Emacs calls
// module functions.

#import <Cocoa/Cocoa.h>
#import <QuartzCore/QuartzCore.h>
#include <emacs-module.h>

int plugin_is_GPL_compatible;

static NSString *const kFieldPrefix = @"my-frame-style-field-";
static NSString *const kShadowPrefix = @"my-frame-style-shadow-";

static emacs_value nil_value(emacs_env *env) { return env->intern(env, "nil"); }
static emacs_value t_value(emacs_env *env) { return env->intern(env, "t"); }

static bool ok(emacs_env *env) {
  return env->non_local_exit_check(env) == emacs_funcall_exit_return;
}

static double number_arg(emacs_env *env, emacs_value value) {
  if (env->eq(env, env->type_of(env, value), env->intern(env, "integer")))
    return (double)env->extract_integer(env, value);
  return env->extract_float(env, value);
}

static NSString *string_arg(emacs_env *env, emacs_value value) {
  ptrdiff_t size = 0;
  if (!env->copy_string_contents(env, value, NULL, &size)) return nil;
  char *buf = malloc(size);
  if (!buf) return nil;
  NSString *s = nil;
  if (env->copy_string_contents(env, value, buf, &size)) s = [NSString stringWithUTF8String:buf];
  free(buf);
  return s;
}

static NSColor *color_arg(emacs_env *env, emacs_value value, double alpha) {
  if (!env->is_not_nil(env, value)) return nil;
  NSString *s = string_arg(env, value);
  unsigned int rgb = 0;
  if (s.length != 7 || [s characterAtIndex:0] != '#' ||
      sscanf(s.UTF8String + 1, "%6x", &rgb) != 1)
    return nil;
  return [NSColor colorWithSRGBRed:((rgb >> 16) & 0xff) / 255.0
                             green:((rgb >> 8) & 0xff) / 255.0
                              blue:(rgb & 0xff) / 255.0
                             alpha:alpha];
}

static emacs_value nth(emacs_env *env, int n, emacs_value list) {
  emacs_value args[] = {env->make_integer(env, n), list};
  return env->funcall(env, env->intern(env, "nth"), 2, args);
}

// The frame's NSWindow, named by a string: the identifier given to it with
// `frame-style-tag', or else its title.  Emacs's `window-id' on NS is not the
// window number, and a module has no other way to reach a frame's window.
static NSWindow *window_for(emacs_env *env, emacs_value name) {
  NSString *want = string_arg(env, name);
  if (!want) return nil;
  for (NSWindow *window in NSApp.windows)
    if ([window.identifier isEqualToString:want]) return window;
  for (NSWindow *window in NSApp.windows)
    if ([window.title isEqualToString:want]) return window;
  return nil;
}

// The view Emacs draws into.
static NSView *emacs_view(NSWindow *window) {
  NSView *view = window.contentView;
  for (NSView *sub in view.subviews)
    if ([sub.className isEqualToString:@"EmacsView"]) return sub;
  return [view.className isEqualToString:@"EmacsView"] ? view : nil;
}

static CALayer *named_sublayer(CALayer *parent, NSString *name) {
  for (CALayer *layer in parent.sublayers)
    if ([layer.name isEqualToString:name]) return layer;
  return nil;
}

// (frame-style-tag TITLE ID): give the window titled TITLE the identifier ID,
// so it can be found by ID once its title changes.
static emacs_value Ftag(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
  NSWindow *window = window_for(env, args[0]);
  NSString *id = string_arg(env, args[1]);
  if (!window || !id) return nil_value(env);
  window.identifier = id;
  return t_value(env);
}

// (frame-style-round WINDOW RADIUS BORDER-COLOR BORDER-WIDTH)
static emacs_value Fround(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
  NSWindow *window = window_for(env, args[0]);
  if (!window) return nil_value(env);
  double radius = number_arg(env, args[1]);
  NSColor *border = color_arg(env, args[2], 1.0);
  double border_width = number_arg(env, args[3]);
  if (!ok(env)) return nil_value(env);

  NSView *view = window.contentView;
  view.wantsLayer = YES;
  CALayer *layer = view.layer;

  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  window.opaque = NO;
  window.backgroundColor = NSColor.clearColor;
  window.hasShadow = YES;
  layer.cornerRadius = radius;
  if (@available(macOS 10.15, *)) layer.cornerCurve = kCACornerCurveContinuous;
  layer.masksToBounds = YES;
  layer.borderWidth = border ? border_width : 0;
  layer.borderColor = border.CGColor;
  [CATransaction commit];
  // The shadow follows the window's opaque pixels; recompute it now that the
  // corners are clear (and after every resize, which is why Lisp calls this
  // again then).
  [window invalidateShadow];
  return t_value(env);
}

// One field: SPEC is (X Y WIDTH HEIGHT RADIUS FILL FILL-ALPHA BORDER SHADOW-ALPHA),
// in points from the top-left of the frame's drawing area.
static bool apply_field(emacs_env *env, NSView *view, int index, emacs_value spec) {
  double v[5];
  for (int i = 0; i < 5; i++) v[i] = number_arg(env, nth(env, i, spec));
  double x = v[0], y = v[1], w = v[2], h = v[3], radius = v[4];
  NSColor *fill = color_arg(env, nth(env, 5, spec), number_arg(env, nth(env, 6, spec)));
  NSColor *border = color_arg(env, nth(env, 7, spec), 1.0);
  double shadow_alpha = number_arg(env, nth(env, 8, spec));
  if (!ok(env) || w <= 0 || h <= 0) return false;

  CALayer *root = view.layer;
  NSString *field_name = [kFieldPrefix stringByAppendingFormat:@"%d", index];
  NSString *shadow_name = [kShadowPrefix stringByAppendingFormat:@"%d", index];
  CALayer *shadow = named_sublayer(root, shadow_name);
  CALayer *field = named_sublayer(root, field_name);
  if (!shadow) {
    shadow = [CALayer layer];
    shadow.name = shadow_name;
    [root addSublayer:shadow];
  }
  if (!field) {
    field = [CALayer layer];
    field.name = field_name;
    [root addSublayer:field];
  }
  BOOL flipped = root.geometryFlipped || view.isFlipped;
  CGFloat top = flipped ? y : root.bounds.size.height - y - h;
  CGRect frame = CGRectMake(x, top, w, h);

  field.frame = frame;
  field.cornerRadius = radius;
  if (@available(macOS 10.15, *)) field.cornerCurve = kCACornerCurveContinuous;
  field.backgroundColor = fill.CGColor;
  field.borderColor = border.CGColor;
  field.borderWidth = border ? 1 : 0;

  // A drop shadow drawn only outside the field: the field is see-through, so
  // a plain layer shadow would darken the text inside it.
  CGFloat spread = 24;
  shadow.frame = CGRectInset(frame, -spread, -spread);
  CGRect inner = CGRectMake(spread, spread, w, h);
  CGPathRef rounded = CGPathCreateWithRoundedRect(inner, radius, radius, NULL);
  shadow.shadowPath = rounded;
  shadow.shadowColor = NSColor.blackColor.CGColor;
  shadow.shadowOpacity = shadow_alpha;
  shadow.shadowRadius = 6;
  shadow.shadowOffset = CGSizeMake(0, flipped ? 2 : -2);
  CAShapeLayer *mask = [CAShapeLayer layer];
  CGMutablePathRef outside = CGPathCreateMutable();
  CGPathAddRect(outside, NULL, shadow.bounds);
  CGPathAddPath(outside, NULL, rounded);
  mask.path = outside;
  mask.fillRule = kCAFillRuleEvenOdd;
  shadow.mask = mask;
  CGPathRelease(outside);
  CGPathRelease(rounded);
  return true;
}

// (frame-style-fields WINDOW SPECS): draw one field per spec over WINDOW and
// remove any others.  SPECS nil removes them all.  Returns t if WINDOW was found.
static emacs_value Ffields(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
  NSWindow *window = window_for(env, args[0]);
  NSView *view = window ? emacs_view(window) : nil;
  if (!view || !view.layer) return nil_value(env);
  emacs_value specs = args[1];
  emacs_value length_args[] = {specs};
  intmax_t count = env->extract_integer(env, env->funcall(env, env->intern(env, "length"), 1, length_args));
  if (!ok(env)) return nil_value(env);

  [CATransaction begin];
  [CATransaction setDisableActions:YES];
  for (int i = 0; i < count; i++) apply_field(env, view, i, nth(env, i, specs));
  for (CALayer *layer in [view.layer.sublayers copy]) {
    NSString *name = layer.name;
    NSString *index = nil;
    if ([name hasPrefix:kFieldPrefix]) index = [name substringFromIndex:kFieldPrefix.length];
    else if ([name hasPrefix:kShadowPrefix]) index = [name substringFromIndex:kShadowPrefix.length];
    if (index && index.intValue >= count) [layer removeFromSuperlayer];
  }
  [CATransaction commit];
  return ok(env) ? t_value(env) : nil_value(env);
}

// (frame-style-titles): the titles and identifiers of the app's visible
// windows, for finding out what to pass as WINDOW.
static emacs_value Ftitles(emacs_env *env, ptrdiff_t nargs, emacs_value *args, void *data) {
  NSMutableString *out = [NSMutableString string];
  for (NSWindow *window in NSApp.windows)
    if (window.isVisible)
      [out appendFormat:@"%@\t%@\n", window.title, window.identifier ?: @""];
  const char *s = out.UTF8String;
  return env->make_string(env, s, strlen(s));
}

static void defun(emacs_env *env, const char *name, ptrdiff_t arity,
                  emacs_value (*fn)(emacs_env *, ptrdiff_t, emacs_value *, void *),
                  const char *doc) {
  emacs_value function = env->make_function(env, arity, arity, fn, doc, NULL);
  emacs_value args[] = {env->intern(env, name), function};
  env->funcall(env, env->intern(env, "defalias"), 2, args);
}

int emacs_module_init(struct emacs_runtime *runtime) {
  if (runtime->size < sizeof(*runtime)) return 1;
  emacs_env *env = runtime->get_environment(runtime);
  defun(env, "frame-style-tag", 2, Ftag,
        "Give the NS window titled TITLE the identifier ID, to find it by later.\n\n"
        "(fn TITLE ID)");
  defun(env, "frame-style-round", 4, Fround,
        "Round the NS window WINDOW (its identifier or title): RADIUS, BORDER-COLOR\n"
        "(#rrggbb or nil), BORDER-WIDTH, and a native shadow.\n\n"
        "(fn WINDOW RADIUS BORDER-COLOR BORDER-WIDTH)");
  defun(env, "frame-style-fields", 2, Ffields,
        "Draw rounded fields over the NS window WINDOW, one per spec in SPECS,\n"
        "each (X Y WIDTH HEIGHT RADIUS FILL FILL-ALPHA BORDER SHADOW-ALPHA).\n"
        "Fields not in SPECS are removed.\n\n"
        "(fn WINDOW SPECS)");
  defun(env, "frame-style-titles", 0, Ftitles,
        "The titles and identifiers of the visible NS windows, for debugging.");
  emacs_value feature = env->intern(env, "frame-style-module");
  env->funcall(env, env->intern(env, "provide"), 1, &feature);
  return 0;
}
