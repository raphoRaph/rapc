FROM continuumio/miniconda3:latest AS apache-php-install

LABEL version="1.1" maintainer="Julien Henriet"

ENV DEBIAN_FRONTEND=noninteractive

RUN echo "phpmyadmin phpmyadmin/dbconfig-install boolean false" | debconf-set-selections \
&& echo "phpmyadmin phpmyadmin/reconfigure-webserver multiselect apache2" | debconf-set-selections \
&& apt-get update \
&& apt-get install -y --no-install-recommends apache2 libapache2-mod-php php php-mysql phpmyadmin \
   php-bz2 php-curl php-gd php-mbstring php-xml php-zip php-bcmath php-intl \
&& rm -rf /var/lib/apt/lists/*

################################################################################################

FROM apache-php-install AS apache-php-config

ARG DOCUMENTROOT="/var/www/localhost/htdocs"

RUN mkdir -p /etc/phpmyadmin/conf.d \
&& { \
  echo "<?php"; \
  echo "\$cfg['blowfish_secret'] = sodium_hex2bin('f16ce59f45714194371b48fe362072dc3b019da7861558cd4ad29e4d6fb13851');"; \
  echo "\$cfg['Servers'] = [1 => ["; \
  echo "  'auth_type' => 'cookie', 'host' => 'mariadb-hostname', 'AllowNoPassword' => false,"; \
  echo "  'controluser' => 'pma', 'controlpass' => 'pma_pass', 'pmadb' => 'phpmyadmin',"; \
  echo "]];"; \
  echo "\$cfg['MysqlSslWarningSafeHosts'] = ['127.0.0.1', 'localhost', 'mariadb-hostname'];"; \
} > /etc/phpmyadmin/conf.d/rapc.php \
# Apache: same document root as the original alpine image (mounted by compose.yaml)
&& mkdir -p ${DOCUMENTROOT} \
&& echo "ServerName 127.0.0.1:80" > /etc/apache2/conf-available/servername.conf \
&& a2enconf servername \
&& sed -i -E "s|DocumentRoot .*|DocumentRoot ${DOCUMENTROOT}|" /etc/apache2/sites-available/000-default.conf \
&& sed -i -E 's|^(display_errors)[[:space:]]*=[[:space:]]*Off$|\1 = On|' /etc/php/*/apache2/php.ini \
&& sed -i -E 's|^(display_startup_errors)[[:space:]]*=[[:space:]]*Off$|\1 = On|' /etc/php/*/apache2/php.ini

# Inform the outside world that this port is opened
EXPOSE 80

# RÉPERTOIRE DE TRAVAIL
WORKDIR  ${DOCUMENTROOT}

ENTRYPOINT ["apache2ctl", "-D", "FOREGROUND"]

# docker build --tag=miniconda-apache-php --target=apache-php-config .

################################################################################################
################################################################################################

FROM alpine AS phpmyadmin-sql
RUN apk add --no-cache phpmyadmin

################################################################################################

FROM alpine AS mariadb-install

LABEL version="1.0" maintainer="Julien Henriet"

RUN apk update \
&& apk add mariadb mariadb-client \
&& rm -rf /var/cache/apk/*

################################################################################################

FROM mariadb-install AS mariadb-config

ARG ROOTPASS="root_pass"

COPY --from=phpmyadmin-sql  /usr/share/webapps/phpmyadmin/sql/create_tables.sql /tmp/create_tables.sql

RUN sed -i -E 's|^(skip\-networking)$|\1 = 0\nport = 3306|' /etc/my.cnf.d/mariadb-server.cnf \
&& mysql_install_db --user=mysql --datadir=/var/lib/mysql \
&& echo '#! /bin/sh' > /usr/local/bin/mariadb_start_background.sh \
&& echo 'cd /usr' >> /usr/local/bin/mariadb_start_background.sh \
&& echo '/usr/bin/mariadbd-safe --datadir=/var/lib/mysql &' >> /usr/local/bin/mariadb_start_background.sh \
&& echo 'while ! test -S /run/mysqld/mysqld.sock; do sleep 1; done' >> /usr/local/bin/mariadb_start_background.sh \
&& chmod +x /usr/local/bin/mariadb_start_background.sh \
&& /usr/local/bin/mariadb_start_background.sh \
&& echo > /tmp/mysql_secure_install_input \
&& for I in n Y ${ROOTPASS} ${ROOTPASS} Y n Y Y; do echo $I >> /tmp/mysql_secure_install_input; done \
&& mysql_secure_installation < /tmp/mysql_secure_install_input \
&& mariadb -uroot -p${ROOTPASS} < /tmp/create_tables.sql \
&& echo "GRANT ALL PRIVILEGES ON *.* TO 'root'@'%' IDENTIFIED BY '${ROOTPASS}' WITH GRANT OPTION;" > /tmp/script.sql \
&& echo "CREATE USER IF NOT EXISTS 'pma'@'%' IDENTIFIED BY 'pma_pass';" >> /tmp/script.sql \
&& echo 'GRANT ALL PRIVILEGES ON `phpmyadmin`.* TO "pma"@"%" WITH GRANT OPTION;' >> /tmp/script.sql \
&& echo 'USE mysql;' >> /tmp/script.sql \
&& echo 'DELETE FROM user WHERE user="PUBLIC";' >> /tmp/script.sql \
&& mariadb -uroot -p${ROOTPASS} < /tmp/script.sql \
&& rm /tmp/mysql_secure_install_input /tmp/create_tables.sql /usr/local/bin/mariadb_start_background.sh /tmp/script.sql

# Inform the outside world that this port is opened
EXPOSE 3306

ENTRYPOINT cd /usr && /usr/bin/mariadbd-safe --datadir=/var/lib/mysql

# docker build --tag=alpine-mariadb --target=mariadb-config .
