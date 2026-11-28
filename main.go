package main

import (
	"flag"
	"fmt"
	"os"
	"path/filepath"
)

// 从用户端获取脚本的启动参数
func getManagerConfig() ManagerConfig {
	refreshTime := 0
	imgPath := ""

	fmt.Println("请输入模版图片文件夹，如img，不输入默认img文件夹")
	fmt.Scanln(&imgPath)

	if imgPath == "" {
		imgPath = "img"
	}

	imgPath = filepath.Clean(imgPath)

	fmt.Println("请输入刷新间隔：（单位毫秒, 不输入默认500毫秒，建议使用500毫秒）")
	fmt.Scanln(&refreshTime)

	if refreshTime > 5000 || refreshTime < 0 {
		panic("refreshTime 过于离谱")
	}

	if refreshTime == 0 {
		refreshTime = 500
	}

	return ManagerConfig{RefreshTime: refreshTime, ImgPath: imgPath}
}

func main() {
	images := flag.String("images", "", "Template image folder (absolute or relative)")
	interval := flag.Int("interval", 500, "Refresh interval in milliseconds (1-5000)")
	check := flag.Bool("check", false, "Load templates and exit without capturing or clicking")
	flag.Parse()

	var cfg ManagerConfig
	if *images == "" && !*check {
		cfg = getManagerConfig()
	} else {
		if *images == "" {
			*images = "img"
		}
		cfg = ManagerConfig{RefreshTime: *interval, ImgPath: filepath.Clean(*images)}
	}
	if cfg.RefreshTime < 1 || cfg.RefreshTime > 5000 {
		fmt.Fprintln(os.Stderr, "Refresh interval must be between 1 and 5000 milliseconds")
		os.Exit(1)
	}
	info, err := os.Stat(cfg.ImgPath)
	if err != nil || !info.IsDir() {
		fmt.Fprintln(os.Stderr, "Cannot open template image folder:", cfg.ImgPath)
		os.Exit(1)
	}
	manager := NewManager(cfg)
	if len(manager.ImgInfos) == 0 {
		fmt.Fprintln(os.Stderr, "No template images found in:", cfg.ImgPath)
		os.Exit(1)
	}
	if *check {
		_, _, score := findTempPos(manager.ImgInfos[0].Img, manager.ImgInfos[0].Img)
		if score < 0.99 {
			fmt.Fprintln(os.Stderr, "OpenCV template self-match failed:", score)
			os.Exit(1)
		}
		fmt.Printf("Loaded %d templates; OpenCV self-match passed.\n", len(manager.ImgInfos))
		return
	}

	manager.work()
}
