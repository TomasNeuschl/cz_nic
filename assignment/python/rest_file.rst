=============
File REST API
=============

* URLs below are relative to a ``base_url``.

``templates/``
==============
Accepts a ``GET`` requests.
Returns a paginated JSON response with a list of message templates in a JSON object.

Pagination schema:
* ``items`` - list of message templates
* ``total`` - total number of items
* ``page`` - current page
* ``size`` - size of the page

A template item contains at least the following keys:

* ``uuid`` - Unique identifier of the template
* ``create_datetime`` - Template creation date and time in ISO format
* ``update_datetime`` - Template last edit date and time in ISO format
* ``type`` - Type of template (numeric index of list such as "e-mail", "SMS")
* ``name`` - Display name of the template


``templates/<uuid>/``
=====================
Accepts a ``GET`` requests.
Returns a JSON response with template details in a JSON object.
A template contains the following keys:

* ``uuid`` - Unique identifier of the template
* ``create_datetime`` - Template creation date and time in ISO format
* ``update_datetime`` - Template last edit date and time in ISO format
* ``type`` - Type of template (e-mail, SMS)
* ``name`` - Display name of the template
* ``content`` - The template

If the template is not found, HTTP code 404 is returned.


``templates/<uuid>/render/``
============================
Accepts a ``POST`` request.
Request may contain JSON formatted values for placeholders in the template. When it's not given any value for a placeholder, it's rendered as an empty string.

Returns the rendered template.
A ``Content-Disposition`` header contains a display name of the template.

If the template is not found, HTTP code 404 is returned.
