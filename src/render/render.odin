package render

import "core:c"
import "core:c/libc"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:sys/posix"

import sdl "vendor:sdl3"
import ttf "vendor:sdl3/ttf"

import vterm "../ffi/vterm"
import p "../session/preferences"
import t "../types"

// TODO: Use 
GlyphEntry :: struct {
	src: sdl.FRect, // Where this glyph lives in the atlas texture.
}

GlyphAtlas :: struct {
	texture:  ^sdl.Texture,
	width:    i32,
	height:   i32,
	cursor_x: i32, // Simple shelf packer.
	cursor_y: i32,
	row_h:    i32,
	glyphs:   map[rune]GlyphEntry,
}

RenderContext :: struct {
	font:        ^ttf.Font,
	renderer:    ^sdl.Renderer,
	text_engine: ^ttf.TextEngine,
	window:      ^sdl.Window,
}

// Helper function for drawing a filled rectangle.
draw_rect :: proc(renderer: ^sdl.Renderer, x, y, w, h: f32, color: vterm.VTermColor) {
	sdl.SetRenderDrawColor(renderer, color.rgb.red, color.rgb.green, color.rgb.blue, 255)
	rect := sdl.FRect {
		x = x,
		y = y,
		w = w,
		h = h,
	}
	sdl.RenderFillRect(renderer, &rect)
}

// Helper function for drawing a gliph.
draw_glyph :: proc(
	render_ctx: ^RenderContext,
	glyph: rune,
	px_x, px_y: f32,
	fg: vterm.VTermColor,
	cell_w, cell_h: f32,
) {
	// Skip drawing if it's an empty space or null character
	if glyph == 0 || glyph == ' ' do return

	sdl_color := sdl.Color{fg.rgb.red, fg.rgb.green, fg.rgb.blue, 255}

	// Rasterize the single rune into an SDL surface using SDL_ttf
	font := render_ctx.font
	renderer := render_ctx.renderer
	surface := ttf.RenderGlyph_Blended(font, u32(glyph), sdl_color)
	if surface == nil do return
	defer sdl.DestroySurface(surface)

	// Convert the surface to an SDL texture for rendering
	texture := sdl.CreateTextureFromSurface(renderer, surface)
	if texture == nil do return
	defer sdl.DestroyTexture(texture)

	dst_rect := sdl.FRect {
		x = px_x,
		y = px_y,
		w = cell_w,
		h = cell_h,
	}

	sdl.RenderTexture(renderer, texture, nil, &dst_rect)
}

render_text_string :: proc(ctx: ^RenderContext, text: string, x, y: f32, color: sdl.Color) {
	c_text := strings.clone_to_cstring(text)
	defer delete(c_text)

	surface := ttf.RenderText_Blended(ctx.font, (^u8)(c_text), 0, color)
	if surface == nil do return
	defer sdl.DestroySurface(surface)

	// TODO: Costly replace with text_engine usage.
	texture := sdl.CreateTextureFromSurface(ctx.renderer, surface)
	if texture == nil do return
	defer sdl.DestroyTexture(texture)

	dst_rect := sdl.FRect {
		x = x,
		y = y,
		w = f32(surface.w),
		h = f32(surface.h),
	}

	sdl.RenderTexture(ctx.renderer, texture, nil, &dst_rect)
}

render_string :: proc(ctx: ^RenderContext, text: string, col, row: f32, color: sdl.Color) {
	x := col * f32(font_w)
	y := row * f32(font_h)

	render_text_string(ctx, text, x, y, color)
}

render_clear :: proc(render_ctx: ^RenderContext, prefs: ^p.Preferences) {
	sdl.SetRenderDrawColor(
		render_ctx.renderer,
		prefs.bg_color.r,
		prefs.bg_color.g,
		prefs.bg_color.b,
		prefs.bg_color.a,
	)
	sdl.RenderClear(render_ctx.renderer)
}

render_ctx_init :: proc(win_w, win_h: i32, prefs: ^p.Preferences) -> ^RenderContext {
	ok := false
	ctx := new(RenderContext)

	// SDL3 init.
	if !sdl.Init({.VIDEO}) {
		fmt.eprintln("Failed to initialize SDL3:", sdl.GetError())
		return nil
	}
	defer if !ok {sdl.Quit()}

	if !ttf.Init() {
		fmt.eprintln("Failed to initialize TTF:", sdl.GetError())
		return nil
	}
	defer if !ok {ttf.Quit()}

	// Load font.
	ctx.font = load_font(prefs)
	defer if !ok {ttf.CloseFont(ctx.font)}

	title_cstr := t.as_cstring(&prefs.title)
	ctx.window = sdl.CreateWindow(title_cstr, win_w, win_h, {.RESIZABLE})
	if ctx.window == nil {
		fmt.eprintln("Failed to initialize TTF:", sdl.GetError())
		return nil
	}
	defer if !ok {sdl.DestroyWindow(ctx.window)}

	sti_ok := sdl.StartTextInput(ctx.window)
	if !sti_ok {
		fmt.eprintfln("SDL.StartTextInput: %s", sdl.GetError())
		return nil
	}
	defer if !ok {_ = sdl.StopTextInput(ctx.window)}

	// Create renderer for the window.
	ctx.renderer = sdl.CreateRenderer(ctx.window, nil)
	if ctx.renderer == nil {
		fmt.eprintln("Failed to create SDL3 renderer:", sdl.GetError())
		return nil}
	defer if !ok {sdl.DestroyRenderer(ctx.renderer)}

	// Create a text engine tied to your SDL renderer.
	ctx.text_engine = ttf.CreateRendererTextEngine(ctx.renderer)
	if ctx.text_engine == nil {
		fmt.eprintln("Failed to create text engine:", sdl.GetError())
		return nil
	}
	defer if !ok {ttf.DestroyRendererTextEngine(ctx.text_engine)}

	ok = true
	return ctx
}

render_ctx_destroy :: proc(ctx: ^RenderContext) {
	ttf.DestroyRendererTextEngine(ctx.text_engine)
	sdl.DestroyRenderer(ctx.renderer)

	_ = sdl.StopTextInput(ctx.window)
	sdl.DestroyWindow(ctx.window)
	ttf.CloseFont(ctx.font)

	ttf.Quit()
	sdl.Quit()
}
