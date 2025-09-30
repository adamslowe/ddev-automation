#!/bin/sh

# todo:
#      add option to change default ddev domain name
#      add a default wordpress gitignore file
#      turn this into an all-in-one ddev management script
#      add option to list existing ddev projects
#      add option to update ddev
#      add option to backup/restore projects
#      add option to prune snapshots
#      add option to delete ddev project



# === Project name prompt with validation ===
# Allowed chars: A-Z a-z 0-9 -
# Reject empty, spaces, and any other special characters
while :; do
    printf '%s' 'What is the project name? (letters, numbers and - only): '
    IFS= read -r projectname

    # Empty?
    if [ -z "$projectname" ]; then
        printf '%s\n' "Project name cannot be empty."
        continue
    fi

    # Invalid characters? (anything not in A-Za-z0-9_-)
    case "$projectname" in
        *[!A-Za-z0-9-]*)
            printf '%s\n' "Invalid name. Use only letters, numbers, and hyphen (-)."
            continue
            ;;
    esac

    # Already exists?
    if [ -e "$projectname" ]; then
        printf '%s\n' "A file or directory named '$projectname' already exists. Please choose another."
        continue
    fi

    # Passed all checks
    # Convert project name to lowercase
    projectname=$(printf '%s' "$projectname" | tr '[:upper:]' '[:lower:]')
    # Remove hyphens for admin username
    clean_projectname=$(printf '%s' "$projectname" | tr -d '-')     
    break
done


#  
# Sets default values and prompts for various options
#

# Ask for PHP version, default = 'default'
php_version="default"
printf 'Enter a supported PHP version [default]: '
IFS= read -r reply
[ -n "$reply" ] && php_version="$reply"

# Ask about installing Adminer addon, with default = 'y'
install_adminer="y"
printf '%s' 'Install Adminer addon? [Y/n] '
IFS= read -r reply
[ -n "$reply" ] && install_adminer="$reply"

# Ask about running DDEV snapshot on stop, with default = 'n'
snapshot_on_stop="n"
printf '%s' 'Run DDEV snapshot every time the project is stopped? [y/N] '
IFS= read -r reply
[ -n "$reply" ] && snapshot_on_stop="$reply"

# Asks for the site title. Default is the project name
site_title="${projectname}"
printf 'Enter site title [%s]: ' "$site_title" 
IFS= read -r reply
[ -n "$reply" ] && site_title="$reply" 

# Ask for admin username, default = 'admin_{projectname}'
admin_user="admin_${clean_projectname}"
printf 'Enter admin username [%s]: ' "$admin_user" 
IFS= read -r reply
[ -n "$reply" ] && admin_user="$reply" 

# Ask about changing default WordPress options
change_options="y"
printf '%s' 'Change default WordPress options to my preferred settings? [Y/n] '
IFS= read -r reply
[ -n "$reply" ] && change_options="$reply"

# Ask about changing default page settings
change_pages="y"
printf '%s' 'Change default WordPress page settings to my preferred settings? [Y/n] '
IFS= read -r reply
[ -n "$reply" ] && change_pages="$reply"

# Ask about installing test data, with default = 'n'
testdata="n"
printf '%s' 'Install theme test data? [y/N] '
IFS= read -r reply
[ -n "$reply" ] && testdata="$reply"


# Normalize inputs to lowercase 'y' or 'n'
case "$change_options" in [Yy]*) change_options=y ;; *) change_options=n ;; esac
case "$change_pages"   in [Yy]*) change_pages=y   ;; *) change_pages=n   ;; esac
case "$testdata"       in [Yy]*) testdata=y       ;; *) testdata=n       ;; esac
case "$install_adminer" in [Yy]*) install_adminer=y ;; *) install_adminer=n ;; esac
case "$snapshot_on_stop" in [Yy]*) snapshot_on_stop=y ;; *) snapshot_on_stop=n ;; esac


#exit 0  # Exit early for testing purposes, remove this line in production script


# Creating and entering the project directory
mkdir -p -- "$projectname" && cd -- "$projectname"

# Create placeholder index.php to avoid DDEV warning
touch index.php

# Set PHP version if specified
if [ "$php_version" != "default" ]; then
    ddev config --php-version="$php_version"
fi

# Optional: Add Adminer Addon if user said yes
if [ "$install_adminer" = "y" ]; then
    ddev add-on get ddev/ddev-adminer && ddev restart
fi

# Create a new DDEV project inside the newly-created folder
# (Primary URL automatically set to `https://<folder>.ddev.site`)
ddev config --project-type=wordpress --project-name="$projectname"

ddev start

# Download WordPress
ddev wp core download

# Use the following installation command
ddev wp core install \
    --url="$DDEV_PRIMARY_URL" \
    --title="$site_title" \
    --admin_user="$admin_user" \
    --admin_email="admin@${projectname}.site" \
    --admin_password=admin

# Configure WordPress
# wp Config Settings
ddev wp config set AUTOMATIC_UPDATER_DISABLED true --raw
ddev wp config set WP_AUTO_UPDATE_CORE false --raw
ddev wp config set DISALLOW_FILE_EDIT true --raw
ddev wp config set CONCATENATE_SCRIPTS true --raw
ddev wp config set COMPRESS_SCRIPTS true --raw
ddev wp config set COMPRESS_CSS true --raw
ddev wp config set ENFORCE_GZIP true --raw
ddev wp config set WP_MEMORY_LIMIT 256M
ddev wp config set WP_ENVIRONMENT_TYPE development

# Changing Site URL and home URL to https
ddev wp option update siteurl "$(ddev wp option get siteurl | sed 's/^http:/https:/')"
ddev wp option update home    "$(ddev wp option get home    | sed 's/^http:/https:/')"

# Install themes & plugins
ddev wp theme delete twentytwentythree twentytwentyfour
ddev wp theme install twentytwentyfive --activate
ddev wp theme update --all
ddev wp plugin delete akismet hello
ddev wp plugin update --all


# Optional: change default WordPress options if user said yes
if [ "$change_options" = "y" ]; then
    # Timezone and Date Settings
    ddev wp option update timezone_string "America/New_York"
    ddev wp option update start_of_week 0
    # Reading Settings
    ddev wp option update rss_use_excerpt 1
    ddev wp option update blog_public 0
    # Discussion Settings
    ddev wp option update default_pingback_flag 0
    ddev wp option update default_ping_status closed
    ddev wp option update default_comment_status closed
    ddev wp option update comment_registration 1
    ddev wp option update comment_moderation 1
    ddev wp option update show_avatars 0
    # Permalink Settings
    ddev wp rewrite structure '/%postname%/' 
    ddev wp rewrite flush
fi


# Optional: change default page and post settings if user said yes
if [ "$change_pages" = "y" ]; then
    # Checks for and Remove sample posts and pages
    post_ids=$(ddev wp post list --post_type='post' --name=hello-world --format=ids)
    [ -n "$post_ids" ] && ddev wp post delete $post_ids --force
    page_ids=$(ddev wp post list --post_type='page' --name=sample-page --format=ids)
    [ -n "$page_ids" ] && ddev wp post delete $page_ids --force

    # Only do the following if we are not installing test data
    if [ "$testdata" = "n" ]; then
        ddev wp option update show_on_front page
        # Create new pages and set them as front page and posts page
        ddev wp post create --post_type=page --post_status=publish --post_title="Home"
        ddev wp post create --post_type=page --post_status=publish --post_title="Articles"
        home_id=$(ddev wp post list --post_type=page --name=home --format=ids)
        [ -n "$home_id" ] && ddev wp option update page_on_front "$home_id"
        posts_id=$(ddev wp post list --post_type=page --name=articles --format=ids)
        [ -n "$posts_id" ] && ddev wp option update page_for_posts "$posts_id"

        # Change the default category name and slug from "Uncategorized" to "General"
        ddev wp term update category 1 --name=General --slug=general

        # Change the built-in privacy policy page since it can only be edited by administrators. 
        # We can manually create a new one when needed.
        privacy_id=$(ddev wp post list --post_type='page' --name=privacy-policy --format=ids)
        if [ -n "$privacy_id" ]; then
            ddev wp post update "$privacy_id" --post_title="WordPress Privacy Policy" --post_name="wordpress-privacy-policy"
        fi
    fi
fi


# Optional: Import theme unit test data if user said yes
if [ "$testdata" = "y" ]; then
    # Import Theme Unit Test Data
    ddev wp plugin install wordpress-importer --activate
    curl -O https://raw.githubusercontent.com/WPTT/theme-unit-test/master/themeunittestdata.wordpress.xml
    ddev wp import ./themeunittestdata.wordpress.xml --authors=create
    rm ./themeunittestdata.wordpress.xml
    ddev wp plugin deactivate wordpress-importer --uninstall
    # Set default post and page if we chose to change page options
    if [ "$change_pages" = "y" ]; then
        ddev wp option update show_on_front page
        # Change Front Page and Posts pages for Theme Unit Test Data 
        home_id=$(ddev wp post list --post_type=page --name=front-page --format=ids)
        [ -n "$home_id" ] && ddev wp option update page_on_front "$home_id"
        posts_id=$(ddev wp post list --post_type=page --name=blog --format=ids)
        [ -n "$posts_id" ] && ddev wp option update page_for_posts "$posts_id"
    fi
fi


# Optional: Add snapshot hook if user said yes
if [ "$snapshot_on_stop" = "y" ]; then
    cat >> .ddev/config.yaml <<'EOF'
hooks:
    pre-stop:
        - exec-host: "ddev snapshot"
EOF
fi


# Print information about the project
printf '\n### Here is the information about your project: ### \n'
printf 'Project name is: %s\n' "$projectname"
printf 'Admin username is: %s\n' "$admin_user"
printf 'Site title is: %s\n' "$site_title"
printf 'PHP version: %s\n' "$php_version"
printf 'Changing default WordPress options: %s\n' "$change_options"
printf 'Changing default WordPress page settings: %s\n' "$change_pages"
printf 'Installing test data: %s\n' "$testdata"
printf 'Installing Adminer addon: %s\n' "$install_adminer"
printf 'Snapshot on stop: %s\n' "$snapshot_on_stop"

# All done! Launch WordPress admin dashboard in your browser
ddev launch wp-admin/