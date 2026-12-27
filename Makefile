.PHONY: help clients-up clients-down clients-restart clients-check clients-logs clients-ios-open clients-mac-open clients-legacy-open clients-ios-smoke

help: ## 显示可用命令
	@grep -E '^[a-zA-Z0-9_-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*?## "}; {printf "  %-20s %s\n", $$1, $$2}'

clients-up: ## 启动统一管理台、寺院管理台，并提示 Apple 应用工程
	@bash scripts/dev/clients-up.sh

clients-down: ## 停止本脚本启动的 Web 管理端 dev server
	@bash scripts/dev/clients-down.sh

clients-restart: clients-down clients-up ## 重启客户端 Web dev server

clients-check: ## 检查 3 个 Web 管理端 URL 与两个 Apple 应用工程
	@bash scripts/dev/clients-check.sh

clients-logs: ## 查看客户端启动日志路径
	@find logs/clients -type f -maxdepth 1 -print 2>/dev/null || true

clients-ios-open: ## 打开四角色 iOS 工程
	@open apps/ios/AskXuan.xcodeproj

clients-mac-open: ## 打开运营与寺院 Mac 工程
	@open apps/macos-admin/AskXuanAdmin.xcodeproj

clients-legacy-open: ## 打开保留的两个 SwiftUI workspace
	@open apps/ios-customer/DongFangApp.xcworkspace
	@open apps/ios-master/MasterApp.xcworkspace

clients-ios-smoke: ## 运行保留的两个旧工程的模拟器脚本
	@bash scripts/e2e/ios-smoke.sh
