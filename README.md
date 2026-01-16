Laravel App Creator plus Nginx Web Server Configuration 
An automated Bash script to scaffold a production-ready Laravel environment on Ubuntu/Debian servers. This script handles everything from directory permissions and Nginx configuration to MySQL database creation and SSL setup.
![alt text](https://img.shields.io/badge/Laravel-FF2D20?style=for-the-badge&logo=laravel&logoColor=white)

![alt text](https://img.shields.io/badge/Ubuntu-E94333?style=for-the-badge&logo=ubuntu&logoColor=white)

![alt text](https://img.shields.io/badge/Nginx-009639?style=for-the-badge&logo=nginx&logoColor=white)

![alt text](https://img.shields.io/badge/MySQL-4479A1?style=for-the-badge&logo=mysql&logoColor=white)
✨ Features
Automated Installation: Installs Laravel 11+ via Composer or Laravel Installer.
Smart Database Setup:
Automatically creates a MySQL database and a dedicated user (avoids root access issues).
Automatically switches Laravel 11's default SQLite configuration to MySQL in the .env file.
Nginx Configuration: Creates virtual host files, sets up symbolic links, and configures PHP-FPM sockets.
Starter Kit Integration: Interactive selection for Laravel Breeze, Livewire, or Laravel UI (Vue/React).
Production Ready:
Configures Systemd Queue Workers.
Sets up Log Rotation.
Generates optimized Laravel caches (config:cache, route:cache).
Security:
Sets strict file permissions (775 for storage/cache).
Optional SSL integration via Let's Encrypt (Certbot).
Hardened Nginx headers.
📋 Prerequisites
Ubuntu 22.04 / 24.04 or Debian 12.
PHP 8.2 or 8.3 with extensions (php-mysql, php-xml, php-curl, etc.).
MySQL/MariaDB Server.
Nginx.
Composer & Node.js/NPM.
🚀 Installation & Usage
Clone the repository:
code
Bash
git clone https://github.com/ijakaa/create-laravel-app.git
cd laravel-deployer
Make the script executable:
code
Bash
chmod +x create-laravel-app.sh
Run the script with sudo:
code
Bash
sudo ./create-laravel-app.sh <app-name> [port] [domain]
💡 Usage Examples
Default (Port 8000, .test domain):
code
Bash
sudo ./create-laravel-app.sh myapp
Custom Port:
code
Bash
sudo ./create-laravel-app.sh blog 9000
Production (Port 80, Real Domain):
code
Bash
sudo ./create-laravel-app.sh myshop 80 localhost
🛠 Troubleshooting Fixed Errors
This version of the script specifically solves several common automation hurdles:
could not find driver (SQLite vs MySQL): Fixed by explicitly updating the .env to DB_CONNECTION=mysql and removing the default SQLite path lines.
Access denied for user 'root'@'localhost': Fixed by creating a dedicated MySQL user for the app. Web applications should never use the root account for database connections.
Permission Denied: Fixed by running all Composer and Artisan commands as the SUDO_USER instead of the root user.
📂 Project Structure Created
code
Text
/var/www/app-name/
├── .env (Configured for MySQL)
├── storage/ (Permissions: 775)
├── bootstrap/cache/ (Permissions: 775)
└── public/ (Nginx Root)

/etc/nginx/sites-available/app-name (Nginx Config)
/etc/systemd/system/app-name-worker.service (Queue Worker)
📝 License
Distributed under the MIT License. See LICENSE for more information.
🤝 Contributing
Contributions are what make the open-source community such an amazing place to learn, inspire, and create.
Fork the Project.
Create your Feature Branch (git checkout -b feature/AmazingFeature).
Commit your Changes (git commit -m 'Add some AmazingFeature').
Push to the Branch (git push origin feature/AmazingFeature).
Open a Pull Request.
Created by Ijakaa and google AI studio 
