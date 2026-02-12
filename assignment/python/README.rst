==========
Assignment
==========

Create a simple CLI application which retrieves and prints data from the described backend. It is used as a storage for e-mail message templates and SMS. Templates are in the jinja2 format.

Environment
===========

There is a server providing a service using a REST API. The REST API is described in `<rest_file.rst>`_

Command line
============

Provide the command ``template-client`` with the following usage:

    Usage: template-client [options] list
           template-client [options] get UUID
           template-client [options] render UUID CONTENT-DATA
           template-client --help

    Subcommands:
      list                  Lists existing templates in a human-readable manner.
      get                   Prints the template source and metadata.
      render                Renders a message which is defined by the template and its content data for placeholders.

    Options:
      --help                Show help.
      --base-url=URL        Set a base URL for a REST server. Default is http://localhost/.
      --output=OUTPUT       Set the file where to store the output. Default is -, i.e. the stdout.

    Example: template-client --base-url=https://example.com/test-service render "8f3c2c4e-9b7a-4c1e-9d8b-2f6f4a1c7b32" '{"name":"Alice","age":25}'


All commands and options need to work as described, but the usage may be formatted differently.
Other options may be provided.

Requirements
============

* Use supported python version (3.10+).
* Third party open source libraries are allowed.
* Linux OS support.
* Unit tests are required.
