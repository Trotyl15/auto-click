package main

import (
	"image"
	"image/color"
	"image/draw"
	"os"
	"path/filepath"
	"testing"
)

func TestFindTempPos(t *testing.T) {
	template := image.NewRGBA(image.Rect(0, 0, 12, 10))
	for y := 0; y < 10; y++ {
		for x := 0; x < 12; x++ {
			template.SetRGBA(x, y, color.RGBA{uint8(x * 19), uint8(y * 23), uint8((x + y) * 11), 255})
		}
	}
	screen := image.NewRGBA(image.Rect(0, 0, 80, 60))
	draw.Draw(screen, image.Rect(23, 17, 35, 27), template, image.Point{}, draw.Src)
	x, y, score := findTempPos(template, screen)
	if x != 23 || y != 17 || score < 0.99 {
		t.Fatalf("match = (%d, %d), %.4f; want (23, 17), >= .99", x, y, score)
	}
}

func TestManagerLoadsAbsoluteFolderWithoutTrailingSlash(t *testing.T) {
	directory := filepath.Join(t.TempDir(), "button screenshots")
	if err := os.Mkdir(directory, 0700); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(filepath.Join("img", "0.png"))
	if err != nil {
		t.Fatal(err)
	}
	path := filepath.Join(directory, "button.png")
	if err := os.WriteFile(path, data, 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(directory, ".DS_Store"), []byte("ignored"), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(filepath.Join(directory, "subfolder"), 0700); err != nil {
		t.Fatal(err)
	}
	manager := NewManager(ManagerConfig{RefreshTime: 500, ImgPath: directory})
	if len(manager.ImgInfos) != 1 || manager.ImgInfos[0].path != path {
		t.Fatalf("unexpected templates: %+v", manager.ImgInfos)
	}
}
