#!/bin/bash

# Laravel App Creation Script - FINAL VERSION
# Usage: sudo ./create-laravel-app.sh <app-name> [port] [domain]

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored output
print_status() {
    echo -e "${BLUE}[*]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[✓]${NC} $1"
}

print_error() {
    echo -e "${RED}[✗]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[!]${NC} $1"
}

# Function to check if running as root
check_root() {
    if [ "$EUID" -ne 0 ]; then
        print_error "Please run as root (use sudo)"
        exit 1
    fi
}

# Function to check requirements
check_requirements() {
    print_status "Checking system requirements..."
    
    # Check PHP
    if ! command -v php &> /dev/null; then
        print_error "PHP is not installed"
        exit 1
    fi
    
    # Check Composer
    if ! command -v composer &> /dev/null; then
        print_error "Composer is not installed"
        exit 1
    fi
    
    # Check Node.js/NPM
    if ! command -v node &> /dev/null; then
        print_warning "Node.js is not installed (needed for frontend)"
    fi
    
    if ! command -v npm &> /dev/null; then
        print_warning "NPM is not installed (needed for frontend)"
    fi
    
    # Check MySQL
    if ! command -v mysql &> /dev/null; then
        print_warning "MySQL client is not installed"
    fi
    
    # Check Nginx
    if ! systemctl is-active --quiet nginx 2>/dev/null; then
        print_warning "Nginx is not running"
    fi
    
    # Check PHP-FPM
    PHP_VERSION=$(php -r "echo PHP_MAJOR_VERSION . '.' . PHP_MINOR_VERSION;" 2>/dev/null || echo "8.3")
    if ! systemctl is-active --quiet "php${PHP_VERSION}-fpm" 2>/dev/null; then
        print_warning "PHP-FPM is not running"
    fi
    
    print_success "Requirements check complete"
}

# Function to create Laravel app
create_laravel_app() {
    local app_name="$1"
    local app_path="/var/www/$app_name"
    
    print_status "Creating Laravel application: $app_name"
    
    # Check if app already exists
    if [ -d "$app_path" ]; then
        print_warning "Directory $app_path already exists"
        read -p "Do you want to remove it? (y/n): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            rm -rf "$app_path"
            print_success "Removed existing directory"
        else
            print_error "Aborting"
            exit 1
        fi
    fi
    
    # Create directory with proper permissions
    mkdir -p "$app_path"
    chown -R $SUDO_USER:www-data "$app_path"
    chmod -R 775 "$app_path"
    
    # Create Laravel project
    print_status "Installing Laravel..."
    cd "$app_path"
    
    # Use Laravel installer or Composer
    if command -v laravel &> /dev/null; then
        sudo -u $SUDO_USER laravel new . --no-interaction
    else
        sudo -u $SUDO_USER composer create-project --prefer-dist laravel/laravel . --no-interaction
    fi
    
    # Set Laravel-specific permissions
    print_status "Setting Laravel permissions..."
    chown -R www-data:www-data storage bootstrap/cache
    chmod -R 775 storage bootstrap/cache
    
    # Set correct file permissions
    find storage -type d -exec chmod 775 {} \;
    find storage -type f -exec chmod 664 {} \;
    find bootstrap/cache -type d -exec chmod 775 {} \;
    find bootstrap/cache -type f -exec chmod 664 {} \;
    
    # Create necessary directories
    mkdir -p storage/framework/{cache,sessions,views}
    mkdir -p bootstrap/cache/{packages,services}
    
    # Create log file
    touch storage/logs/laravel.log
    chown www-data:www-data storage/logs/laravel.log
    chmod 664 storage/logs/laravel.log
    
    # Set .env file
    if [ ! -f ".env" ]; then
        cp .env.example .env
        php artisan key:generate --no-interaction
    fi
    
    print_success "Laravel application created successfully"
}

# Function to configure Nginx
configure_nginx() {
    local app_name="$1"
    local port="$2"
    local domain="$3"
    local app_path="/var/www/$app_name"
    
    print_status "Configuring Nginx..."
    
    # Create Nginx configuration
    local nginx_conf="/etc/nginx/sites-available/$app_name"
    
    cat > "$nginx_conf" << EOF
server {
    listen ${port};
    server_name ${domain};
    root ${app_path}/public;
    index index.php index.html index.htm;
    
    access_log /var/log/nginx/${app_name}_access.log;
    error_log /var/log/nginx/${app_name}_error.log;
    
    add_header X-Frame-Options "SAMEORIGIN";
    add_header X-Content-Type-Options "nosniff";
    add_header X-XSS-Protection "1; mode=block";
    
    location / {
        try_files \$uri \$uri/ /index.php?\$query_string;
    }
    
    location ~ \.php\$ {
        include snippets/fastcgi-php.conf;
        fastcgi_pass unix:/var/run/php/php8.3-fpm.sock;
        fastcgi_param SCRIPT_FILENAME \$realpath_root\$fastcgi_script_name;
        include fastcgi_params;
        
        # Add these for permission issues
        fastcgi_param PHP_VALUE "upload_max_filesize=100M \n post_max_size=100M";
        fastcgi_read_timeout 300;
    }
    
    location ~ /\.ht {
        deny all;
    }
    
    location ~* \.(jpg|jpeg|png|gif|ico|css|js|woff|woff2|ttf|svg)\$ {
        expires 1y;
        add_header Cache-Control "public, immutable";
    }
    
    # Allow Let's Encrypt validation
    location ^~ /.well-known/acme-challenge/ {
        allow all;
        root /var/www/html;
    }
}
EOF
    
    # Enable site
    ln -sf "$nginx_conf" "/etc/nginx/sites-enabled/$app_name"
    
    # Test and reload Nginx
    if nginx -t; then
        systemctl reload nginx
        print_success "Nginx configuration applied"
    else
        print_error "Nginx configuration test failed"
        exit 1
    fi
}

# Function to create database
create_database() {
    local app_name="$1"
    local db_name=$(echo "${app_name}" | tr '-' '_')
    local db_user=$(echo "root" | tr '-' '_')
    local db_pass="123456789"

    print_status "Creating MySQL database: $db_name"
    
    # Create DB and User
    mysql -e "CREATE DATABASE IF NOT EXISTS \`$db_name\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;"
    #mysql -e "CREATE USER IF NOT EXISTS '$db_user'@'localhost' IDENTIFIED BY '$db_pass';"
    #mysql -e "GRANT ALL PRIVILEGES ON \`$db_name\`.* TO '$db_user'@'localhost';"
    #mysql -e "FLUSH PRIVILEGES;"

    # IMPORTANT: Update .env and switch from SQLite to MySQL
    print_status "Updating .env configuration..."
    
    # 1. Force DB_CONNECTION to mysql (Laravel 11 defaults to sqlite)
    sed -i "s/^DB_CONNECTION=.*/DB_CONNECTION=mysql/" .env
    # 2. Update Host, Port, DB, User, Pass
    sed -i "s/^# DB_HOST=.*/DB_HOST=127.0.0.1/" .env || sed -i "s/^DB_HOST=.*/DB_HOST=127.0.0.1/" .env
    sed -i "s/^# DB_PORT=.*/DB_PORT=3306/" .env || sed -i "s/^DB_PORT=.*/DB_PORT=3306/" .env
    sed -i "s/^# DB_DATABASE=.*/DB_DATABASE=$db_name/" .env || sed -i "s/^DB_DATABASE=.*/DB_DATABASE=$db_name/" .env
    sed -i "s/^# DB_USERNAME=.*/DB_USERNAME=$db_user/" .env || sed -i "s/^DB_USERNAME=.*/DB_USERNAME=$db_user/" .env
    sed -i "s/^# DB_PASSWORD=.*/DB_PASSWORD=$db_pass/" .env || sed -i "s/^DB_PASSWORD=.*/DB_PASSWORD=$db_pass/" .env

    print_success "Database configured: $db_name"
}
# Function to set up SSL (optional)
setup_ssl() {
    local app_name="$1"
    local domain="$2"
    local port="$3"
    
    if [ "$port" = "80" ] || [ "$port" = "443" ]; then
        read -p "Do you want to set up SSL with Let's Encrypt? (y/n): " -n 1 -r
        echo
        if [[ $REPLY =~ ^[Yy]$ ]]; then
            print_status "Setting up SSL..."
            
            # Check if certbot is installed
            if ! command -v certbot &> /dev/null; then
                print_warning "Certbot not installed, installing..."
                apt-get update
                apt-get install -y certbot python3-certbot-nginx
            fi
            
            # Run Certbot
            if certbot --nginx -d "$domain" --non-interactive --agree-tos --register-unsafely-without-email; then
                print_success "SSL certificate installed"
            else
                print_warning "SSL setup failed, continuing without SSL"
            fi
        fi
    fi
}

# Function to install starter kit - UPDATED
install_starter_kit() {
    local app_name="$1"
    local app_path="/var/www/$app_name"
    
    print_status "Installing starter kit..."
    
    cd "$app_path"
    
    # Ask for starter kit
    echo ""
    echo "╔══════════════════════════════════════════╗"
    echo "║        SELECT STARTER KIT                ║"
    echo "╠══════════════════════════════════════════╣"
    echo "║ 1. Vue (Laravel UI)                      ║"
    echo "║ 2. React (Laravel UI)                    ║"
    echo "║ 3. Breeze (Vue/React/Blade/API)          ║"
    echo "║ 4. Livewire (Full-stack)                 ║"
    echo "║ 5. API (API-only backend)                ║"
    echo "║ 6. None (Plain Laravel)                  ║"
    echo "╚══════════════════════════════════════════╝"
    echo ""
    
    read -p "Select starter kit (1-6): " kit_choice
    
    case $kit_choice in
        1)
            print_status "Installing Vue with Laravel UI..."
            composer require laravel/ui
            php artisan ui vue --auth
            install_npm_dependencies
            print_success "Vue starter kit installed"
            ;;
        2)
            print_status "Installing React with Laravel UI..."
            composer require laravel/ui
            php artisan ui react --auth
            install_npm_dependencies
            print_success "React starter kit installed"
            ;;
        3)
            print_status "Installing Laravel Breeze..."
            composer require laravel/breeze --dev
            echo "Select Breeze stack:"
            echo "  1. Blade (Traditional)"
            echo "  2. Vue"
            echo "  3. React"
            echo "  4. API"
            read -p "Choice (1-4): " breeze_choice
            case $breeze_choice in
                1) STACK="blade";;
                2) STACK="vue";;
                3) STACK="react";;
                4) STACK="api";;
                *) STACK="blade";;
            esac
            php artisan breeze:install --$STACK
            install_npm_dependencies
            print_success "Breeze ($STACK) starter kit installed"
            ;;
        4)
            print_status "Installing Laravel Livewire..."
            composer require livewire/livewire
            php artisan livewire:publish --config
            print_success "Livewire installed"
            ;;
        5)
            print_status "Setting up API-only..."
            composer require laravel/sanctum
            php artisan vendor:publish --provider="Laravel\Sanctum\SanctumServiceProvider"
            print_success "API setup complete"
            ;;
        *)
            print_status "Skipping starter kit installation"
            ;;
    esac
}

# Function to install NPM dependencies
install_npm_dependencies() {
    if command -v npm &> /dev/null; then
        print_status "Installing NPM dependencies..."
        
        # Fix package.json for Vite compatibility
        if [ -f "package.json" ]; then
            # Update package.json with correct Vite versions
            cat > package.json << 'EOF'
{
    "private": true,
    "type": "module",
    "scripts": {
        "dev": "vite",
        "build": "vite build"
    },
    "devDependencies": {
        "@vitejs/plugin-vue": "^4.5.0",
        "axios": "^1.6.1",
        "laravel-vite-plugin": "^1.0",
        "vite": "^5.0.0",
        "vue": "^3.4.0"
    },
    "dependencies": {
        "bootstrap": "^5.3.2"
    }
}
EOF
        fi
        
        # Install with legacy peer deps to avoid conflicts
        npm install --legacy-peer-deps
        
        # Run build
        npm run build 2>/dev/null || print_warning "NPM build had issues (check manually)"
        
        print_success "NPM dependencies installed"
    else
        print_warning "NPM not installed, skipping frontend dependencies"
    fi
}

# Function to optimize Laravel
optimize_laravel() {
    local app_name="$1"
    local app_path="/var/www/$app_name"
    
    print_status "Optimizing Laravel..."
    
    cd "$app_path"
     # Run migrations if wanted
    read -p "Run database migrations? (y/n): " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        php artisan migrate --force
    fi
    
    # Clear caches first
    php artisan config:clear
    php artisan cache:clear
    php artisan view:clear
    php artisan route:clear
    
    # Run optimizations
    php artisan config:cache
    php artisan route:cache
    php artisan view:cache
    
    # Set storage link
    php artisan storage:link
    
   
    print_success "Laravel optimized"
}

# Function to create systemd service for queue
create_queue_service() {
    local app_name="$1"
    local app_path="/var/www/$app_name"
    
    print_status "Creating queue worker service..."
    
    local service_file="/etc/systemd/system/${app_name}-worker.service"
    
    cat > "$service_file" << EOF
[Unit]
Description=${app_name} Laravel Queue Worker
After=network.target

[Service]
Type=simple
User=www-data
Group=www-data
WorkingDirectory=${app_path}
ExecStart=/usr/bin/php artisan queue:work --sleep=3 --tries=3 --max-time=3600
Restart=always
RestartSec=3
StandardOutput=journal
StandardError=journal

[Install]
WantedBy=multi-user.target
EOF
    
    systemctl daemon-reload
    systemctl enable "${app_name}-worker" --now
    sleep 2
    
    if systemctl is-active --quiet "${app_name}-worker"; then
        print_success "Queue worker service created and started"
    else
        print_warning "Queue worker service created but failed to start (check logs)"
    fi
}

# Function to set up monitoring
setup_monitoring() {
    local app_name="$1"
    
    print_status "Setting up monitoring..."
    
    # Create log rotation
    local logrotate_conf="/etc/logrotate.d/${app_name}"
    
    cat > "$logrotate_conf" << EOF
/var/www/${app_name}/storage/logs/*.log {
    daily
    missingok
    rotate 14
    compress
    delaycompress
    notifempty
    create 640 www-data www-data
    sharedscripts
    postrotate
        /usr/bin/chmod 775 /var/www/${app_name}/storage/logs
        /usr/bin/chown www-data:www-data /var/www/${app_name}/storage/logs/laravel.log
        systemctl reload nginx 2>/dev/null || true
    endscript
}
EOF
    
    print_success "Monitoring setup complete"
}

# Function to add to hosts file (for local development)
add_to_hosts() {
    local domain="$1"
    
    if [[ "$domain" == *".test" ]] || [[ "$domain" == *".local" ]]; then
        print_status "Adding to /etc/hosts for local development..."
        
        if ! grep -q "$domain" /etc/hosts; then
            echo "127.0.0.1 $domain" >> /etc/hosts
            print_success "Added $domain to /etc/hosts"
        else
            print_warning "$domain already exists in /etc/hosts"
        fi
    fi
}

# Function to create summary
create_summary() {
    local app_name="$1"
    local port="$2"
    local domain="$3"
    local app_path="/var/www/$app_name"
    
    print_success "================================================"
    print_success "LARAVEL APPLICATION CREATED SUCCESSFULLY"
    print_success "================================================"
    echo ""
    echo " Application Details:"
    echo "   Name:          ${app_name}"
    echo "   Path:          ${app_path}"
    echo "   URL:           http://${domain}:${port}"
    echo "   Domain:        ${domain}"
    echo "   Port:          ${port}"
    echo ""
    echo " Services:"
    echo "   Nginx:         sudo systemctl status nginx"
    echo "   PHP-FPM:       sudo systemctl status php8.3-fpm"
    echo "   Queue Worker:  sudo systemctl status ${app_name}-worker"
    echo ""
    echo " Next Steps:"
    echo "   1. Visit your application: http://${domain}:${port}"
    echo "   2. Check logs: tail -f /var/log/nginx/${app_name}_error.log"
    echo "   3. Laravel logs: tail -f ${app_path}/storage/logs/laravel.log"
    echo "   4. Database: Check /var/www/${app_name}/.env for credentials"
    echo ""
    if [[ "$domain" == *".test" ]] || [[ "$domain" == *".local" ]]; then
        echo " Local Development:"
        echo "   Added to /etc/hosts: 127.0.0.1 ${domain}"
    fi
    echo ""
    print_success "================================================"
}

# Main function
main() {
    clear
    
    echo "================================================"
    echo "      WOZITECH v1.0"
    echo "================================================"
    
    # Check if running as root
    check_root
    
    # Get parameters
    if [ $# -eq 0 ]; then
        print_error "Usage: $0 <app-name> [port] [domain]"
        echo "Examples:"
        echo "  $0 myapp                    # port 8000, myapp.test"
        echo "  $0 blog 9000               # port 9000, blog.test"
        echo "  $0 shop 8080 shop.local    # custom domain"
        exit 1
    fi
    
    local app_name="$1"
    local port="${2:-8000}"
    local domain="${3:-$app_name.test}"
    
    # Display configuration
    echo ""
    echo " Configuration Details:"
    echo "   Application Name: $app_name"
    echo "   Port:            $port"
    echo "   Domain:          $domain"
    echo ""
    
    # Confirmation
    read -p "Proceed with creation? (y/n): " -n 1 -r
    echo
    if [[ ! $REPLY =~ ^[Yy]$ ]]; then
        print_error "Aborted by user"
        exit 0
    fi
    
    # Step-by-step execution
    check_requirements
    create_laravel_app "$app_name"
    configure_nginx "$app_name" "$port" "$domain"
    create_database "$app_name"
    install_starter_kit "$app_name"
    optimize_laravel "$app_name"
    create_queue_service "$app_name"
    setup_monitoring "$app_name"
    add_to_hosts "$domain"
    
    # Optional SSL (only for standard ports)
    setup_ssl "$app_name" "$domain" "$port"
    
    create_summary "$app_name" "$port" "$domain"
    
    # Final step
    echo ""
    print_success "🎉 All done! Your Laravel application is ready."
    echo ""
    echo "Quick test:"
    echo "  curl -I http://${domain}:${port} 2>/dev/null | head -1"
    curl -I "http://${domain}:${port}" 2>/dev/null | head -1 || echo "  (Server might need a moment to start)"
}

# Run main function with all arguments
main "$@"
