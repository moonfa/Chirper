# =================================================================
# 阶段 1: 构建阶段 (Build Stage) - 负责安装 Composer 依赖和编译前端资源 (如果需要)
# =================================================================
FROM composer:2 AS composer_builder

# 设置工作目录
WORKDIR /app
# 复制 composer 文件以利用缓存
COPY composer.json composer.lock ./
# 安装 composer 依赖
RUN composer install --no-dev --optimize-autoloader

# =================================================================
# 阶段 2: 运行时阶段 (Runtime Stage) - 负责提供 PHP 运行环境和 Web 服务器
# =================================================================
# 使用轻量级 PHP FPM 镜像作为生产环境基础
FROM php:8.3-fpm-alpine AS final

# 1. 安装系统依赖：Nginx (Web服务器) 和常用 PHP 扩展
RUN apk update && apk add --no-cache \
    nginx \
    supervisor \
    # 数据库驱动
    mysql-client \
    # 必要的扩展
    oniguruma-dev \
    libxml2-dev \
    # 清理缓存
    && rm -rf /var/cache/apk/*

# 2. 安装 PHP 扩展 (根据你的项目需求添加，例如 pdo_mysql)
RUN docker-php-ext-install pdo pdo_mysql opcache bcmath exif

# 3. 设置工作目录和复制应用代码
WORKDIR /var/www/html
# 复制构建阶段安装好的依赖
COPY --from=composer_builder /app/vendor /var/www/html/vendor
# 复制应用代码（排除 Dockerfile 和 .git 等，请确保您的项目根目录有 .dockerignore 文件）
COPY . .

# 4. 设置文件权限
RUN chown -R www-data:www-data /var/www/html/storage /var/www/html/bootstrap/cache \
    && chmod -R 775 /var/www/html/storage /var/www/html/bootstrap/cache

# 5. 配置 Nginx 和 PHP-FPM（让它们监听 Cloud Run 要求的 $PORT）
# 复制 Nginx 和 PHP-FPM 配置文件
COPY ./docker/nginx/default.conf /etc/nginx/conf.d/default.conf
COPY ./docker/supervisor/supervisord.conf /etc/supervisor/conf.d/supervisord.conf

# 6. 暴露端口（Cloud Run 容器必须监听 $PORT 环境变量）
# 容器内部 Nginx 监听 8080 端口，Cloud Run 会自动映射到外部端口
EXPOSE 8080

# 7. 定义启动命令
# 使用 Supervisor 同时启动 Nginx 和 PHP-FPM 进程
CMD ["/usr/bin/supervisord", "-c", "/etc/supervisor/conf.d/supervisord.conf"]